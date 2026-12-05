from datetime import UTC, datetime
from typing import Literal
from uuid import UUID, uuid4

from pydantic import BaseModel, ConfigDict, Field
from sqlalchemy import func, select
from sqlalchemy.ext.asyncio import AsyncSession

from app.core.config import settings
from app.core.problems import CommandProblem
from app.modules.audit.service import record_event
from app.modules.customer_support.models import (
    CaseEvent,
    CaseMessage,
    OfflineRefund,
    SupportCase,
    SupportDecision,
)
from app.modules.delivery.proof_models import DoorPayment
from app.modules.notifications.events import enqueue
from app.modules.orders.carts import Body, EditRevision
from app.modules.orders.lifecycle import lock_order, owner_order
from app.modules.orders.models import Order, OrderItem
from app.modules.payments.models import PaymentCapture, RefundRequest
from app.modules.payments.refunds import request_refund


class CaseInput(Body):
    category: Literal[
        "MISSING_PRODUCT",
        "INCORRECT_PRODUCT",
        "DAMAGED_GOODS",
        "PAYMENT",
        "DELIVERY",
        "CANCELLATION",
        "REFUND",
        "RETURN",
    ]
    order_item_id: UUID | None = None
    message: str = Field(min_length=3, max_length=2000)


class MessageInput(Body):
    message: str = Field(min_length=3, max_length=2000)


class StaffMessageInput(MessageInput):
    internal: bool = Field(default=False, strict=True)


class Transition(EditRevision):
    state: Literal["UNDER_REVIEW", "WAITING_CUSTOMER", "ESCALATED", "RESOLVED", "CLOSED"]
    reason: str = Field(min_length=4, max_length=120)


class Remedy(EditRevision):
    amount_paise: int = Field(strict=True, gt=0, le=10**12)
    reason: str = Field(min_length=4, max_length=500)


class PayoutEvidence(EditRevision):
    payout_reference: str = Field(pattern=r"^[A-Za-z0-9_-]{8,96}$")


class CaseView(BaseModel):
    model_config = ConfigDict(from_attributes=True)
    id: UUID
    order_id: UUID
    order_item_id: UUID | None
    category: str
    state: str
    revision: int


class MessageView(BaseModel):
    model_config = ConfigDict(from_attributes=True)
    id: UUID
    visibility: str
    message: str
    created_at: datetime


class CaseDetail(CaseView):
    messages: list[MessageView]


class DecisionView(BaseModel):
    case_id: UUID
    reference: UUID
    mode: Literal["GATEWAY", "OFFLINE"]


async def open_case(
    db: AsyncSession,
    customer: UUID,
    order_id: UUID,
    key: UUID,
    body: CaseInput,
    *,
    staff_actor: UUID | None = None,
) -> CaseView:
    order = await owner_order(db, customer, order_id)
    if body.order_item_id and not await db.scalar(
        select(OrderItem.id).where(
            OrderItem.id == body.order_item_id, OrderItem.order_id == order.id
        )
    ):
        raise CommandProblem(404, "SUPPORT_ORDER_ITEM_NOT_FOUND")
    row = SupportCase(
        id=uuid4(),
        order_id=order.id,
        store_id=order.store_id,
        customer_id=customer,
        order_item_id=body.order_item_id,
        category=body.category,
    )
    db.add(row)
    await db.flush()
    author = staff_actor or customer
    db.add(
        CaseMessage(case_id=row.id, author_id=author, visibility="CUSTOMER", message=body.message)
    )
    _record(db, row, order, None, author, key, "CASE_OPENED")
    return CaseView.model_validate(row)


async def scoped_case(
    db: AsyncSession,
    case_id: UUID,
    *,
    customer: UUID | None = None,
    store: UUID | None = None,
    lock: bool = False,
) -> SupportCase:
    query = select(SupportCase).where(SupportCase.id == case_id)
    if customer is not None:
        query = query.where(SupportCase.customer_id == customer)
    if store is not None:
        query = query.where(SupportCase.store_id == store)
    row = await db.scalar(
        query.with_for_update().execution_options(populate_existing=True) if lock else query
    )
    if row is None:
        raise CommandProblem(404, "SUPPORT_CASE_NOT_FOUND")
    return row


async def detail(db: AsyncSession, row: SupportCase, *, staff: bool = False) -> CaseDetail:
    query = select(CaseMessage).where(CaseMessage.case_id == row.id)
    if not staff:
        query = query.where(CaseMessage.visibility == "CUSTOMER")
    messages = list(
        await db.scalars(query.order_by(CaseMessage.created_at, CaseMessage.id).limit(100))
    )
    return CaseDetail(
        **CaseView.model_validate(row).model_dump(),
        messages=[MessageView.model_validate(message) for message in messages],
    )


async def message(
    db: AsyncSession, row: SupportCase, actor: UUID, key: UUID, text: str, *, internal: bool = False
) -> MessageView:
    if row.state in {"CLOSED", "RESOLVED"}:
        raise CommandProblem(409, "SUPPORT_CASE_CLOSED")
    entry = CaseMessage(
        case_id=row.id,
        author_id=actor,
        visibility="INTERNAL" if internal else "CUSTOMER",
        message=text,
    )
    db.add(entry)
    order = await db.get(Order, row.order_id)
    previous = row.state
    if actor == row.customer_id and row.state == "WAITING_CUSTOMER":
        row.state = "UNDER_REVIEW"
    row.revision += 1
    _record(
        db,
        row,
        order,
        previous,
        actor,
        key,
        "CASE_MESSAGE_ADDED",
        notify=not internal and actor != row.customer_id,
    )
    await db.flush()
    return MessageView.model_validate(entry)


def require_revision(row: SupportCase, expected: int) -> None:
    if row.revision != expected:
        raise CommandProblem(409, "SUPPORT_CASE_REVISION_CONFLICT")


async def transition(
    db: AsyncSession,
    row: SupportCase,
    actor: UUID,
    key: UUID,
    body: Transition,
    *,
    admin: bool,
) -> CaseView:
    require_revision(row, body.expected_revision)
    allowed = {
        "OPEN": {"UNDER_REVIEW", "ESCALATED"},
        "UNDER_REVIEW": {"WAITING_CUSTOMER", "ESCALATED", "RESOLVED"},
        "WAITING_CUSTOMER": {"UNDER_REVIEW", "ESCALATED"},
        "RESOLUTION_PROPOSED": {"RESOLVED", "ESCALATED"},
        "ESCALATED": {"UNDER_REVIEW", "RESOLVED"} if admin else set(),
        "RESOLVED": {"CLOSED"},
    }
    if body.state not in allowed.get(row.state, set()):
        raise CommandProblem(409, "SUPPORT_TRANSITION_NOT_ALLOWED")
    if row.handler_id not in {None, actor} and not admin:
        raise CommandProblem(403, "SUPPORT_HANDLER_SCOPE_DENIED")
    if body.state == "RESOLVED":
        await _require_settled_remedies(db, row.id)
        db.add(
            SupportDecision(
                case_id=row.id,
                actor_id=actor,
                kind="EXPLANATION",
                reason=body.reason,
                request_id=key,
            )
        )
    previous = row.state
    row.handler_id = actor
    row.state = body.state
    row.revision += 1
    order = await db.get(Order, row.order_id)
    _record(db, row, order, previous, actor, key, body.reason)
    return CaseView.model_validate(row)


async def _require_settled_remedies(db: AsyncSession, case_id: UUID) -> None:
    hanging = await db.scalar(
        select(SupportDecision.id)
        .join(RefundRequest, RefundRequest.id == SupportDecision.refund_id)
        .where(SupportDecision.case_id == case_id, RefundRequest.state != "SETTLED")
        .limit(1)
    )
    offline = await db.scalar(
        select(OfflineRefund.id)
        .where(OfflineRefund.case_id == case_id, OfflineRefund.confirmed_at.is_(None))
        .limit(1)
    )
    if hanging or offline:
        raise CommandProblem(409, "SUPPORT_REMEDY_NOT_SETTLED")


async def approve_remedy(
    db: AsyncSession,
    store: UUID,
    case_id: UUID,
    actor: UUID,
    key: UUID,
    body: Remedy,
    *,
    admin: bool,
) -> DecisionView:
    scoped = await scoped_case(db, case_id, store=store)
    order = await lock_order(db, scoped.order_id, store)
    row = await scoped_case(db, case_id, store=store, lock=True)
    require_revision(row, body.expected_revision)
    if row.state != "UNDER_REVIEW" and not (admin and row.state == "ESCALATED"):
        raise CommandProblem(409, "SUPPORT_CASE_NOT_UNDER_REVIEW")
    if row.handler_id not in {None, actor} and not admin:
        raise CommandProblem(403, "SUPPORT_HANDLER_SCOPE_DENIED")
    cap = None if admin else settings.payment_manager_refund_limit_paise
    if cap is not None and body.amount_paise > cap:
        raise CommandProblem(403, "REFUND_REQUIRES_SUPER_ADMIN")
    capture = await db.scalar(
        select(PaymentCapture).where(
            PaymentCapture.order_id == order.id, PaymentCapture.outcome == "CONFIRMED"
        )
    )
    if capture:
        allocation = {row.order_item_id: body.amount_paise} if row.order_item_id else {}
        refund = await request_refund(
            db,
            store,
            capture.id,
            body.amount_paise,
            "SUPPORT_APPROVED",
            key,
            actor,
            items=allocation,
            authority_limit=cap,
        )
        reference, gateway, kind, mode = refund.id, refund.id, "REFUND", "GATEWAY"
    else:
        paid = await db.get(DoorPayment, order.id)
        reserved = await db.scalar(
            select(func.coalesce(func.sum(OfflineRefund.amount_paise), 0)).where(
                OfflineRefund.order_id == order.id
            )
        )
        if paid is None or reserved + body.amount_paise > paid.amount_paise:
            raise CommandProblem(409, "OFFLINE_REFUND_EXCEEDS_COLLECTION")
        if cap is not None and reserved + body.amount_paise > cap:
            raise CommandProblem(403, "REFUND_REQUIRES_SUPER_ADMIN")
        reference, gateway, kind, mode = uuid4(), None, "OFFLINE_REFUND", "OFFLINE"
        db.add(
            OfflineRefund(
                id=reference,
                order_id=order.id,
                case_id=row.id,
                requested_by=actor,
                amount_paise=body.amount_paise,
            )
        )
    db.add(
        SupportDecision(
            case_id=row.id,
            actor_id=actor,
            kind=kind,
            refund_id=gateway,
            reason=body.reason,
            request_id=key,
        )
    )
    previous = row.state
    row.handler_id = actor
    row.state = "RESOLUTION_PROPOSED"
    row.revision += 1
    _record(db, row, order, previous, actor, key, "REFUND_APPROVED")
    return DecisionView(case_id=row.id, reference=reference, mode=mode)


async def confirm_payout(
    db: AsyncSession,
    store: UUID,
    case_id: UUID,
    refund_id: UUID,
    actor: UUID,
    key: UUID,
    body: PayoutEvidence,
) -> DecisionView:
    scoped = await scoped_case(db, case_id, store=store)
    order = await lock_order(db, scoped.order_id, store)
    row = await scoped_case(db, case_id, store=store, lock=True)
    require_revision(row, body.expected_revision)
    payout = await db.get(OfflineRefund, refund_id, with_for_update=True)
    if payout is None or payout.case_id != row.id:
        raise CommandProblem(404, "OFFLINE_REFUND_NOT_FOUND")
    if payout.requested_by == actor:
        raise CommandProblem(403, "OFFLINE_REFUND_REQUIRES_SEPARATE_REVIEW")
    if payout.confirmed_at:
        raise CommandProblem(409, "OFFLINE_REFUND_ALREADY_SETTLED")
    if await db.scalar(
        select(OfflineRefund.id).where(OfflineRefund.payout_ref == body.payout_reference)
    ):
        raise CommandProblem(409, "PAYOUT_REFERENCE_ALREADY_USED")
    payout.confirmed_at = datetime.now(UTC)
    payout.confirmed_by = actor
    payout.payout_ref = body.payout_reference
    row.revision += 1
    _record(db, row, order, row.state, actor, key, "OFFLINE_PAYOUT_EVIDENCE_REVIEWED")
    return DecisionView(case_id=row.id, reference=payout.id, mode="OFFLINE")


def _record(
    db: AsyncSession,
    row: SupportCase,
    order: Order,
    previous: str | None,
    actor: UUID,
    key: UUID,
    reason: str,
    *,
    notify: bool = True,
) -> None:
    db.add(
        CaseEvent(
            case_id=row.id,
            actor_id=actor,
            from_state=previous,
            to_state=row.state,
            reason=reason,
            request_id=key,
        )
    )
    record_event(
        db,
        action="support.case.change",
        outcome="SUCCESS",
        target_type="support_case",
        target_id=row.id,
        actor_user_id=actor,
        store_id=row.store_id,
        request_id=key,
        facts={"state": row.state},
    )
    if notify:
        enqueue(
            db,
            aggregate_type="support_case",
            aggregate_id=row.id,
            version=row.revision,
            event_type="SUPPORT_CASE_UPDATED",
            customer=row.customer_id,
            store=row.store_id,
            public_ref=order.public_ref,
        )
