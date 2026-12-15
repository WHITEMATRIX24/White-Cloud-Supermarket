from datetime import UTC, datetime, timedelta
from hmac import compare_digest, digest
from secrets import randbelow
from typing import Literal
from uuid import UUID, uuid4

from pydantic import BaseModel, Field
from sqlalchemy import func, select, update
from sqlalchemy.ext.asyncio import AsyncSession

from app.core.config import settings
from app.core.problems import CommandProblem
from app.modules.assisted_orders.models import DoorCollection
from app.modules.audit.service import record_event
from app.modules.customer_support.models import OfflineRefund
from app.modules.delivery.dispatch import (
    active_attempt,
    audit_assignment,
    locked_delivery,
    require_rider,
    unsafe_dispatched_stock,
)
from app.modules.delivery.models import DeliveryAttempt, DeliveryTask, DispatchBagScan
from app.modules.delivery.proof_models import (
    DeliveryOtp,
    DeliveryProof,
    DoorPayment,
    DoorUpiSession,
)
from app.modules.delivery.returns_models import ReturnReceipt
from app.modules.identity.authorization import ActorContext, PermissionCode, has_permission
from app.modules.identity.customer_models import CustomerProfile
from app.modules.identity.customer_otp import OtpSender
from app.modules.notifications.events import staff_notice
from app.modules.notifications.providers import otp_sender
from app.modules.orders.adjustments import adjusted_payable
from app.modules.orders.carts import Body
from app.modules.orders.checkout import OrderRef, append_history
from app.modules.orders.lifecycle import _exception, order_items
from app.modules.orders.models import Order
from app.modules.payments.models import PaymentCapture, RefundRequest

OTP_LIFETIME = timedelta(minutes=5)
RESEND_DELAY = timedelta(seconds=30)
MAX_GUESSES = 5


class CashInput(Body):
    amount_paise: int = Field(strict=True, gt=0)


class CollectionView(BaseModel):
    order_id: UUID
    amount_paise: int
    method: Literal["CASH", "UPI"]


class OtpView(BaseModel):
    challenge_id: UUID
    expires_at: datetime


class VerifyOtp(Body):
    challenge_id: UUID
    code: str = Field(pattern=r"^[0-9]{6}$")


class Failure(Body):
    reason: Literal[
        "CUSTOMER_UNAVAILABLE",
        "ADDRESS_ISSUE",
        "COLLECTION_FAILED",
        "DELIVERY_REFUSED",
        "OPERATIONAL_EXCEPTION",
    ]


class Reattempt(Body):
    rider_id: UUID
    reason: Literal["CUSTOMER_RESCHEDULED", "ADDRESS_CONFIRMED", "COLLECTION_RESOLVED"]


def get_delivery_otp_sender() -> OtpSender | None:
    return otp_sender(settings.msg91_delivery_otp_template)


def otp_secret() -> bytes:
    secret = settings.delivery_otp_secret
    value = secret.get_secret_value().encode() if secret else b""
    if len(value) < 32:
        raise CommandProblem(503, "DELIVERY_OTP_UNAVAILABLE")
    return value


async def in_delivery(
    db: AsyncSession,
    store: UUID,
    task_id: UUID,
    actor: ActorContext,
    permission: PermissionCode = PermissionCode.DELIVERY_COMPLETE,
) -> tuple[DeliveryTask, DeliveryAttempt, Order]:
    task, order = await locked_delivery(db, store, task_id)
    await require_rider(db, task, actor, permission)
    attempt = await active_attempt(db, task)
    if attempt is None or attempt.state != "OUT_FOR_DELIVERY" or order.status != "OUT_FOR_DELIVERY":
        raise CommandProblem(409, "DELIVERY_NOT_IN_PROGRESS")
    return task, attempt, order


async def collect_cash(
    db: AsyncSession, store: UUID, task_id: UUID, actor: ActorContext, key: UUID, body: CashInput
) -> CollectionView:
    _, attempt, order = await in_delivery(
        db, store, task_id, actor, PermissionCode.DELIVERY_COLLECT
    )
    if await db.scalar(select(DoorUpiSession.id).where(DoorUpiSession.order_id == order.id)):
        raise CommandProblem(409, "DELIVERY_UPI_RECONCILIATION_REQUIRED")
    return await record_collection(db, order, attempt, actor.user_id, key, body.amount_paise)


async def record_collection(
    db: AsyncSession,
    order: Order,
    attempt: DeliveryAttempt,
    rider: UUID,
    key: UUID,
    amount: int,
    *,
    provider_reference: str | None = None,
) -> CollectionView:
    collection = await db.get(DoorCollection, order.id, with_for_update=True)
    if collection is None or collection.state not in {"COLLECTION_DUE", "COLLECTION_FAILED"}:
        raise CommandProblem(409, "DELIVERY_COLLECTION_NOT_DUE")
    if amount != await adjusted_payable(db, order):
        raise CommandProblem(409, "DELIVERY_COLLECTION_AMOUNT_MISMATCH")
    method = "UPI" if provider_reference is not None else "CASH"
    db.add(
        DoorPayment(
            order_id=order.id,
            attempt_id=attempt.id,
            rider_id=rider,
            amount_paise=amount,
            method=method,
            provider_reference=provider_reference,
            request_id=key,
        )
    )
    collection.state = "PAID"
    record_event(
        db,
        action="delivery.payment.collect",
        outcome="SUCCESS",
        target_type="delivery_attempt",
        target_id=attempt.id,
        actor_user_id=rider,
        store_id=order.store_id,
        request_id=key,
        facts={"method": method, "amount_paise": str(amount)},
    )
    return CollectionView(order_id=order.id, amount_paise=amount, method=method)


async def _require_paid(db: AsyncSession, order: Order) -> None:
    payable = await adjusted_payable(db, order)
    collection = await db.get(DoorCollection, order.id)
    if collection:
        payment = await db.get(DoorPayment, order.id)
        refunded = await db.scalar(
            select(func.coalesce(func.sum(OfflineRefund.amount_paise), 0)).where(
                OfflineRefund.order_id == order.id
            )
        )
        paid = (
            collection.state == "PAID"
            and payment is not None
            and payment.amount_paise - refunded == payable
        )
    else:
        capture = await db.scalar(
            select(PaymentCapture).where(
                PaymentCapture.order_id == order.id, PaymentCapture.outcome == "CONFIRMED"
            )
        )
        refunded = (
            await db.scalar(
                select(func.coalesce(func.sum(RefundRequest.amount_paise), 0)).where(
                    RefundRequest.capture_id == capture.id
                )
            )
            if capture
            else 0
        )
        paid = capture is not None and capture.amount_paise - refunded >= payable
    if not paid:
        raise CommandProblem(409, "DELIVERY_PAYMENT_REQUIRED")


def _verifier(secret: bytes, attempt_id: UUID, challenge_id: UUID, code: str) -> str:
    return digest(
        secret, attempt_id.bytes + challenge_id.bytes + code.encode("ascii"), "sha256"
    ).hex()


async def prepare_otp(
    db: AsyncSession, store: UUID, task_id: UUID, actor: ActorContext, key: UUID, secret: bytes
) -> tuple[OtpView, str, str]:
    _, attempt, order = await in_delivery(db, store, task_id, actor)
    if order.safety_blocked:
        raise CommandProblem(409, "DELIVERY_SAFETY_HOLD")
    await _require_paid(db, order)
    previous = await db.scalar(
        select(DeliveryOtp)
        .where(
            DeliveryOtp.attempt_id == attempt.id,
            DeliveryOtp.revoked_at.is_(None),
            DeliveryOtp.consumed_at.is_(None),
        )
        .with_for_update()
    )
    now = datetime.now(UTC)
    if previous and previous.created_at > now - RESEND_DELAY:
        raise CommandProblem(429, "DELIVERY_OTP_RESEND_LIMIT")
    if previous:
        previous.revoked_at = now
        await db.flush()
    customer = await db.get(CustomerProfile, order.customer_id)
    identifier = uuid4()
    otp = f"{randbelow(1_000_000):06d}"
    expires = now + OTP_LIFETIME
    db.add(
        DeliveryOtp(
            id=identifier,
            attempt_id=attempt.id,
            code_digest=_verifier(secret, attempt.id, identifier, otp),
            expires_at=expires,
        )
    )
    record_event(
        db,
        action="delivery.otp.issue",
        outcome="SUCCESS",
        target_type="delivery_attempt",
        target_id=attempt.id,
        actor_user_id=actor.user_id,
        store_id=order.store_id,
        request_id=key,
    )
    return OtpView(challenge_id=identifier, expires_at=expires), otp, customer.phone_e164


async def mark_otp_sent(db: AsyncSession, challenge_id: UUID) -> None:
    now = datetime.now(UTC)
    changed = await db.scalar(
        update(DeliveryOtp)
        .where(
            DeliveryOtp.id == challenge_id,
            DeliveryOtp.revoked_at.is_(None),
            DeliveryOtp.expires_at > now,
        )
        .values(sent_at=now)
        .returning(DeliveryOtp.id)
    )
    if changed is None:
        raise CommandProblem(409, "DELIVERY_OTP_EXPIRED")


async def finish_delivery(
    db: AsyncSession,
    store: UUID,
    task_id: UUID,
    actor: ActorContext,
    key: UUID,
    body: VerifyOtp,
    secret: bytes,
) -> OrderRef | None:
    task, attempt, order = await in_delivery(db, store, task_id, actor)
    if order.safety_blocked:
        raise CommandProblem(409, "DELIVERY_SAFETY_HOLD")
    await _require_paid(db, order)
    otp = await db.get(DeliveryOtp, body.challenge_id, with_for_update=True)
    now = datetime.now(UTC)
    if await unsafe_dispatched_stock(db, order, now):
        raise CommandProblem(409, "DELIVERY_SAFETY_HOLD")
    usable = (
        otp is not None
        and otp.attempt_id == attempt.id
        and otp.sent_at is not None
        and otp.consumed_at is None
        and otp.revoked_at is None
        and otp.expires_at > now
        and otp.failed_attempts < MAX_GUESSES
    )
    if not usable or not compare_digest(
        otp.code_digest, _verifier(secret, attempt.id, body.challenge_id, body.code)
    ):
        if usable:
            otp.failed_attempts += 1
        if await db.get(DoorPayment, order.id):
            await _exception(db, order, "PAYMENT_COLLECTED_PROOF_FAILED", attempt.id, key)
        return None
    bags = await db.scalar(
        select(func.count())
        .select_from(DispatchBagScan)
        .where(DispatchBagScan.attempt_id == attempt.id)
    )
    if not bags:
        raise CommandProblem(409, "DELIVERY_BAG_PROOF_REQUIRED")
    otp.consumed_at = now
    db.add(
        DeliveryProof(
            order_id=order.id,
            attempt_id=attempt.id,
            challenge_id=otp.id,
            rider_id=actor.user_id,
            request_id=key,
            bag_count=bags,
            verified_at=now,
        )
    )
    for item in await order_items(db, order.id):
        item.fulfilled_quantity = item.quantity - item.cancelled_quantity
    order.status = task.state = attempt.state = "DELIVERED"
    order.revision += 1
    order.updated_at = attempt.completed_at = now
    append_history(db, order, "OUT_FOR_DELIVERY", "DELIVERY_PROOF_VERIFIED", key, actor.user_id)
    await db.flush()
    return OrderRef.model_validate(order)


async def fail_delivery(
    db: AsyncSession, store: UUID, task_id: UUID, actor: ActorContext, key: UUID, body: Failure
) -> OrderRef:
    task, attempt, order = await in_delivery(db, store, task_id, actor)
    now = datetime.now(UTC)
    order.status = task.state = "DELIVERY_FAILED"
    order.revision += 1
    order.updated_at = attempt.completed_at = now
    attempt.state = "FAILED"
    attempt.failure_reason = body.reason
    await db.execute(
        update(DeliveryOtp)
        .where(
            DeliveryOtp.attempt_id == attempt.id,
            DeliveryOtp.revoked_at.is_(None),
            DeliveryOtp.consumed_at.is_(None),
        )
        .values(revoked_at=now)
    )
    collection = await db.get(DoorCollection, order.id, with_for_update=True)
    if collection and collection.state == "COLLECTION_DUE" and body.reason == "COLLECTION_FAILED":
        collection.state = "COLLECTION_FAILED"
    if await db.get(DoorPayment, order.id):
        await _exception(db, order, "PAID_DELIVERY_FAILED", attempt.id, key)
    append_history(db, order, "OUT_FOR_DELIVERY", body.reason, key, actor.user_id)
    return OrderRef.model_validate(order)


async def authorize_reattempt(
    db: AsyncSession, store: UUID, task_id: UUID, actor: UUID, key: UUID, body: Reattempt
) -> OrderRef:
    task, order = await locked_delivery(db, store, task_id)
    if task.state != "DELIVERY_FAILED" or order.status != "DELIVERY_FAILED" or order.safety_blocked:
        raise CommandProblem(409, "DELIVERY_REATTEMPT_NOT_AVAILABLE")
    if await db.scalar(select(ReturnReceipt.id).where(ReturnReceipt.task_id == task.id).limit(1)):
        raise CommandProblem(409, "DELIVERY_RETURN_ALREADY_STARTED")
    count = await db.scalar(
        select(func.count()).select_from(DeliveryAttempt).where(DeliveryAttempt.task_id == task.id)
    )
    if count >= settings.delivery_max_attempts:
        raise CommandProblem(409, "DELIVERY_REATTEMPT_LIMIT")
    if not await has_permission(
        db,
        ActorContext(body.rider_id),
        PermissionCode.DELIVERY_COMPLETE,
        store_id=store,
        resource_user_id=body.rider_id,
    ):
        raise CommandProblem(409, "RIDER_NOT_ELIGIBLE")
    staff_notice(
        db,
        user=body.rider_id,
        store=store,
        event_type="DELIVERY_ASSIGNED",
        task=task.id,
        request=key,
    )
    task.rider_id = body.rider_id
    task.state = "ASSIGNED"
    order.revision += 1
    order.updated_at = datetime.now(UTC)
    audit_assignment(db, task, actor, key, "REATTEMPT")
    append_history(db, order, "DELIVERY_FAILED", body.reason, key, actor)
    return OrderRef.model_validate(order)
