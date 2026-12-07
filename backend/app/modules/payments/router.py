from datetime import datetime
from hashlib import sha256
from typing import Annotated, Literal
from uuid import UUID

from fastapi import APIRouter, Depends, Header, Request
from pydantic import BaseModel, ConfigDict, Field
from sqlalchemy import select

from app.core.config import settings
from app.core.problems import CommandProblem
from app.modules.assisted_orders.models import DoorCollection
from app.modules.catalogue.router import WRITE_ERRORS, Actor, Db, RequestId, WorkflowRoute
from app.modules.customer_support.models import OfflineRefund
from app.modules.delivery.proof_models import DoorPayment
from app.modules.identity.address_router import Customer, private_address_response
from app.modules.identity.authorization import PermissionCode, has_permission
from app.modules.orders.adjustments import adjusted_payable
from app.modules.orders.checkout import require_checkout_enabled
from app.modules.orders.lifecycle import owner_order
from app.modules.orders.models import Order
from app.modules.orders.router import _customer, _staff
from app.modules.payments.models import PaymentAttempt, PaymentCapture, RefundRequest
from app.modules.payments.providers import configured_provider
from app.modules.payments.refunds import request_refund
from app.modules.payments.service import create_hosted_attempt, record_notice

router = APIRouter(
    route_class=WorkflowRoute,
    tags=["payments"],
    responses=WRITE_ERRORS,
    dependencies=[Depends(private_address_response)],
)
MAX_WEBHOOK_BYTES = 64 * 1024
LocalSignature = Annotated[str | None, Header(alias="X-Payment-Signature", max_length=128)]
RazorpaySignature = Annotated[str | None, Header(alias="X-Razorpay-Signature", max_length=128)]
RazorpayEventId = Annotated[str | None, Header(alias="X-Razorpay-Event-Id", max_length=96)]


class AttemptView(BaseModel):
    id: UUID
    order_id: UUID
    hosted_url: str
    expires_at: datetime


class WebhookReceipt(BaseModel):
    received: bool = True


class RefundLine(BaseModel):
    model_config = ConfigDict(extra="forbid")
    order_item_id: UUID
    amount_paise: Annotated[int, Field(strict=True, gt=0, le=10**12)]


class RefundInput(BaseModel):
    model_config = ConfigDict(extra="forbid")
    amount_paise: Annotated[int, Field(strict=True, gt=0, le=10**12)]
    reason: Literal["SUPPORT_APPROVED", "ORDER_CANCELLED", "SHORTAGE"]
    items: list[RefundLine] = Field(default_factory=list, max_length=50)


class RefundView(BaseModel):
    model_config = ConfigDict(from_attributes=True)
    id: UUID
    amount_paise: int
    reason: str
    state: Literal["REQUESTED", "PROCESSING", "SETTLED", "REVIEW"]


class CaptureView(BaseModel):
    id: UUID
    amount_paise: int
    currency: str
    outcome: str
    refunds: list[RefundView]


class AttemptState(BaseModel):
    model_config = ConfigDict(from_attributes=True)
    id: UUID
    state: Literal["CREATING", "OPEN", "FAILED", "EXPIRED", "CAPTURED"]
    expires_at: datetime


class DoorPaymentSummary(BaseModel):
    model_config = ConfigDict(from_attributes=True)
    method: Literal["CASH", "UPI"]
    amount_paise: int
    provider_reference: str | None = None
    collected_at: datetime


class PaymentView(BaseModel):
    order_id: UUID
    payable_paise: int
    current_payable_paise: int
    status: Literal[
        "PENDING",
        "FAILED",
        "PAID",
        "EXPIRED",
        "VOIDED",
        "REFUND_PENDING",
        "PARTIALLY_REFUNDED",
        "REFUNDED",
        "REFUND_FAILED",
        "COLLECTION_DUE",
        "COLLECTION_FAILED",
    ]
    captures: list[CaptureView]
    attempts: list[AttemptState]
    offline_refunded_paise: int = 0
    door_payment: DoorPaymentSummary | None = None


@router.post("/orders/{order_id}/payment-attempts", status_code=201)
async def hosted_checkout(order_id: UUID, key: RequestId, db: Db, actor: Customer) -> AttemptView:
    require_checkout_enabled()
    await _customer(db, actor, orders=True)
    attempt = await create_hosted_attempt(db, configured_provider(), actor.user_id, order_id, key)
    return AttemptView(
        id=attempt.id,
        order_id=attempt.order_id,
        hosted_url=attempt.hosted_url,
        expires_at=attempt.expires_at,
    )


@router.get("/orders/{order_id}/payment")
async def customer_payment(order_id: UUID, db: Db, actor: Customer) -> PaymentView:
    await _customer(db, actor, orders=True)
    return await _payment_view(db, await owner_order(db, actor.user_id, order_id))


@router.get("/manager/stores/{store_id}/orders/{order_id}/payment")
async def store_payment(store_id: UUID, order_id: UUID, db: Db, actor: Actor) -> PaymentView:
    await _staff(db, actor, PermissionCode.REFUND_DECIDE, store_id)
    order = await db.get(Order, order_id)
    if order is None or order.store_id != store_id:
        raise CommandProblem(404, "ORDER_NOT_FOUND")
    return await _payment_view(db, order)


@router.post("/manager/stores/{store_id}/payment-captures/{capture_id}/refunds", status_code=201)
async def authorize_refund(
    store_id: UUID, capture_id: UUID, body: RefundInput, key: RequestId, db: Db, actor: Actor
) -> RefundView:
    await _staff(db, actor, PermissionCode.REFUND_DECIDE, store_id)
    items = {line.order_item_id: line.amount_paise for line in body.items}
    if len(items) != len(body.items):
        raise CommandProblem(422, "REFUND_DUPLICATE_ITEM")
    unrestricted = await has_permission(db, actor, PermissionCode.PLATFORM_RULES)
    result = await request_refund(
        db,
        store_id,
        capture_id,
        body.amount_paise,
        body.reason,
        key,
        actor.user_id,
        items=items,
        authority_limit=None if unrestricted else settings.payment_manager_refund_limit_paise,
    )
    response = RefundView.model_validate(result)
    await db.commit()
    return response


async def _payment_view(db: Db, order: Order) -> PaymentView:
    attempts = [
        AttemptState.model_validate(row)
        for row in await db.scalars(
            select(PaymentAttempt)
            .where(PaymentAttempt.order_id == order.id)
            .order_by(PaymentAttempt.created_at, PaymentAttempt.id)
        )
    ]
    rows = await db.execute(
        select(PaymentCapture, RefundRequest)
        .outerjoin(RefundRequest, RefundRequest.capture_id == PaymentCapture.id)
        .where(PaymentCapture.order_id == order.id)
        .order_by(PaymentCapture.recorded_at, RefundRequest.created_at)
    )
    captures: dict[UUID, CaptureView] = {}
    for capture, refund in rows:
        entry = captures.setdefault(
            capture.id,
            CaptureView(
                id=capture.id,
                amount_paise=capture.amount_paise,
                currency=capture.currency,
                outcome=capture.outcome,
                refunds=[],
            ),
        )
        if refund:
            entry.refunds.append(RefundView.model_validate(refund))
    related = list(captures.values())
    accepted = [capture for capture in related if capture.outcome == "CONFIRMED"]
    accounted = accepted or related
    refunds = [refund for capture in accounted for refund in capture.refunds]
    settled = sum(refund.amount_paise for refund in refunds if refund.state == "SETTLED")
    offline_settled = 0
    door_payment: DoorPayment | None = None
    if any(refund.state == "REVIEW" for refund in refunds):
        state = "REFUND_FAILED"
    elif any(refund.state in {"REQUESTED", "PROCESSING"} for refund in refunds):
        state = "REFUND_PENDING"
    elif settled:
        state = (
            "REFUNDED"
            if settled == sum(capture.amount_paise for capture in accounted)
            else "PARTIALLY_REFUNDED"
        )
    elif accepted:
        state = "PAID"
    else:
        collection = await db.get(DoorCollection, order.id)
        state = (
            collection.state
            if collection
            else {"PAYMENT_EXPIRED": "EXPIRED", "CANCELLED": "VOIDED"}.get(order.status, "PENDING")
        )
        if (
            state == "PENDING"
            and any(attempt.state == "FAILED" for attempt in attempts)
            and all(attempt.state in {"FAILED", "EXPIRED"} for attempt in attempts)
        ):
            state = "FAILED"
        if collection and collection.state == "PAID":
            door_payment = await db.get(DoorPayment, order.id)
            offline = list(
                await db.scalars(select(OfflineRefund).where(OfflineRefund.order_id == order.id))
            )
            offline_settled = sum(
                row.amount_paise for row in offline if row.confirmed_at is not None
            )
            if any(row.confirmed_at is None for row in offline):
                state = "REFUND_PENDING"
            elif offline_settled > 0:
                state = (
                    "REFUNDED"
                    if door_payment and offline_settled == door_payment.amount_paise
                    else "PARTIALLY_REFUNDED"
                )
    return PaymentView(
        order_id=order.id,
        payable_paise=order.payable_paise,
        current_payable_paise=await adjusted_payable(db, order),
        status=state,
        captures=related,
        attempts=attempts,
        offline_refunded_paise=offline_settled,
        door_payment=DoorPaymentSummary.model_validate(door_payment) if door_payment else None,
    )


@router.post("/payments/webhooks/{provider}", status_code=202)
async def webhook(
    provider: str,
    request: Request,
    db: Db,
    local_signature: LocalSignature = None,
    razorpay_signature: RazorpaySignature = None,
    razorpay_event_id: RazorpayEventId = None,
) -> WebhookReceipt:
    adapter = configured_provider()
    if adapter.name != provider:
        raise CommandProblem(404, "PAYMENT_PROVIDER_NOT_FOUND")
    body = bytearray()
    async for chunk in request.stream():
        if len(body) + len(chunk) > MAX_WEBHOOK_BYTES:
            raise CommandProblem(413, "PAYMENT_EVENT_TOO_LARGE")
        body.extend(chunk)
    signature = local_signature if adapter.name == "local" else razorpay_signature
    notice = adapter.verify_notice(bytes(body), signature or "", razorpay_event_id)
    await record_notice(db, provider, notice, sha256(body).hexdigest())
    await db.commit()
    return WebhookReceipt()
