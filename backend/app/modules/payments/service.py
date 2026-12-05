from datetime import UTC, datetime
from hashlib import sha256
from uuid import UUID, uuid4

from sqlalchemy import func, select
from sqlalchemy.ext.asyncio import AsyncSession

from app.core.problems import CommandProblem
from app.modules.identity.addresses import lock_address_owner
from app.modules.notifications.events import enqueue
from app.modules.orders.confirmation import confirm_capture
from app.modules.orders.lifecycle import _exception, lock_order, owner_order
from app.modules.orders.models import Order
from app.modules.payments.models import PaymentAttempt, PaymentCapture, PaymentEvent, RefundRequest
from app.modules.payments.providers import (
    AttemptNotice,
    CaptureNotice,
    HostedPaymentProvider,
    ProviderNotice,
)


async def create_hosted_attempt(
    db: AsyncSession,
    provider: HostedPaymentProvider,
    owner: UUID,
    order_id: UUID,
    request_id: UUID,
) -> PaymentAttempt:
    scoped = await owner_order(db, owner, order_id)
    order = await lock_order(db, order_id, scoped.store_id)
    _payable(order)
    result = await db.scalar(
        select(PaymentAttempt).where(
            PaymentAttempt.order_id == order_id,
            PaymentAttempt.request_id == request_id,
        )
    )
    if result and result.provider != provider.name:
        raise CommandProblem(409, "PAYMENT_PROVIDER_CHANGED")
    if result and result.state in {"EXPIRED", "FAILED"}:
        raise CommandProblem(409, "PAYMENT_ATTEMPT_TERMINAL")
    if result and result.hosted_url:
        return result
    if result is None:
        result = PaymentAttempt(
            id=uuid4(),
            order_id=order.id,
            request_id=request_id,
            provider=provider.name,
            expires_at=order.reservation_deadline,
        )
        db.add(result)
    attempt_id, amount, expires_at, store_id = (
        result.id,
        order.payable_paise,
        result.expires_at,
        order.store_id,
    )
    await db.commit()

    # The provider receives the same durable reference if the response is lost.
    link = await provider.hosted_link(attempt_id, amount, expires_at)
    order = await lock_order(db, order_id, store_id)
    result = await db.get(PaymentAttempt, attempt_id, populate_existing=True)
    if result.remote_link_id and result.remote_link_id != link.remote_id:
        raise CommandProblem(409, "PAYMENT_LINK_RECONCILIATION_REQUIRED")
    result.remote_link_id = link.remote_id
    result.hosted_url = link.url
    if result.state == "CREATING":
        result.state = "OPEN"
    await db.commit()
    _payable(order)
    return result


def _payable(order: Order) -> None:
    if (
        order.status != "PENDING_PAYMENT"
        or datetime.now(UTC) >= order.reservation_deadline
        or order.payable_paise <= 0
    ):
        raise CommandProblem(409, "ORDER_NOT_PAYABLE")


async def _provider_lock(db: AsyncSession, provider: str, kind: str, reference: str) -> None:
    value = sha256(f"payments:{provider}:{kind}:{reference}".encode()).digest()
    number = int.from_bytes(value[:8], "big", signed=True)
    await db.execute(select(func.pg_advisory_xact_lock(number)))


async def record_notice(
    db: AsyncSession,
    provider: str,
    notice: ProviderNotice,
    payload_digest: str,
    *,
    at: datetime | None = None,
) -> PaymentEvent:
    await _provider_lock(db, provider, "event", notice.event_id)
    prior = await db.scalar(
        select(PaymentEvent).where(
            PaymentEvent.provider == provider, PaymentEvent.event_id == notice.event_id
        )
    )
    if prior:
        if prior.payload_digest != payload_digest:
            raise CommandProblem(409, "PAYMENT_EVENT_ID_REUSED")
        return prior
    event = PaymentEvent(
        id=uuid4(),
        provider=provider,
        event_id=notice.event_id,
        event_type=notice.event_type,
        payload_digest=payload_digest,
        outcome="OBSERVED",
    )
    if notice.event_type == "CAPTURED" and notice.capture:
        await _record_capture(db, event, notice.capture, at)
    elif notice.event_type in {"FAILED", "EXPIRED"} and notice.attempt:
        await _record_attempt_state(db, event, notice.attempt)
    db.add(event)
    await db.flush()
    return event


async def _record_capture(
    db: AsyncSession, event: PaymentEvent, notice: CaptureNotice, at: datetime | None
) -> None:
    provider = event.provider
    await _provider_lock(db, provider, "capture", notice.payment_id)
    attempt = await db.get(PaymentAttempt, notice.attempt_id)
    if attempt is None or attempt.provider != provider:
        event.outcome = "UNKNOWN_PAYMENT_ATTEMPT"
        return
    event.attempt_id = attempt.id
    scoped = await db.get(Order, attempt.order_id)
    await lock_address_owner(db, scoped.customer_id)
    order = await lock_order(db, scoped.id, scoped.store_id)
    at = at or datetime.now(UTC)
    await db.refresh(attempt)
    if attempt.remote_link_id != notice.link_id:
        # A provider can deliver a signed event before the hosted-link response is recorded.
        if attempt.remote_link_id is None:
            raise CommandProblem(503, "PAYMENT_LINK_PENDING")
        event.outcome = "PAYMENT_LINK_MISMATCH"
        await _exception(db, order, event.outcome, attempt.id, event.id)
        return
    previous = await db.scalar(
        select(PaymentCapture).where(
            PaymentCapture.provider == provider,
            PaymentCapture.remote_payment_id == notice.payment_id,
        )
    )
    if previous:
        if (previous.attempt_id, previous.amount_paise, previous.currency) == (
            attempt.id,
            notice.amount_paise,
            notice.currency,
        ):
            event.capture_id = previous.id
            event.outcome = "CAPTURE_ALREADY_RECORDED"
        else:
            event.outcome = "PAYMENT_CAPTURE_MISMATCH"
            await _exception(db, order, event.outcome, attempt.id, event.id)
        return
    outcome = await _apply_capture(db, order, notice, at, event.id)
    attempt.state = "CAPTURED"
    capture = PaymentCapture(
        id=uuid4(),
        attempt_id=attempt.id,
        order_id=order.id,
        provider=provider,
        remote_payment_id=notice.payment_id,
        amount_paise=notice.amount_paise,
        currency=notice.currency,
        outcome=outcome,
        recorded_at=at,
    )
    db.add(capture)
    await db.flush()
    event.capture_id = capture.id
    event.outcome = outcome
    if outcome == "CONFIRMED":
        enqueue(
            db,
            aggregate_type="payment_capture",
            aggregate_id=capture.id,
            version=1,
            event_type="PAYMENT_PAID",
            customer=order.customer_id,
            store=order.store_id,
            public_ref=order.public_ref,
        )
    else:
        await _exception(db, order, "PAYMENT_CAPTURE_REVIEW", capture.id, event.id)
        refund_id = uuid4()
        db.add(
            RefundRequest(
                id=refund_id,
                capture_id=capture.id,
                request_id=event.id,
                amount_paise=capture.amount_paise,
                reason=outcome,
                state="REQUESTED" if notice.currency == "INR" else "REVIEW",
            )
        )
        if notice.currency == "INR":
            enqueue(
                db,
                aggregate_type="refund",
                aggregate_id=refund_id,
                version=1,
                event_type="REFUND_INITIATED",
                customer=order.customer_id,
                store=order.store_id,
                public_ref=order.public_ref,
            )


async def _record_attempt_state(
    db: AsyncSession, event: PaymentEvent, notice: AttemptNotice
) -> None:
    attempt = await db.get(PaymentAttempt, notice.attempt_id)
    if attempt is None or attempt.provider != event.provider:
        event.outcome = "UNKNOWN_PAYMENT_ATTEMPT"
        return
    event.attempt_id = attempt.id
    scoped = await db.get(Order, attempt.order_id)
    await lock_order(db, scoped.id, scoped.store_id)
    await db.refresh(attempt)
    if attempt.remote_link_id is None:
        raise CommandProblem(503, "PAYMENT_LINK_PENDING")
    if attempt.remote_link_id != notice.link_id:
        event.outcome = "PAYMENT_LINK_MISMATCH"
        return
    if attempt.state not in {"CAPTURED", "EXPIRED"}:
        attempt.state = event.event_type
        event.outcome = "ATTEMPT_STATE_RECORDED"
    else:
        event.outcome = "ATTEMPT_STATE_PRESERVED"


async def _apply_capture(
    db: AsyncSession, order: Order, notice: CaptureNotice, at: datetime, key: UUID
) -> str:
    if notice.currency != "INR" or notice.amount_paise != order.payable_paise:
        return "PAYMENT_AMOUNT_OR_CURRENCY_MISMATCH"
    confirmed_capture = await db.scalar(
        select(PaymentCapture.id).where(
            PaymentCapture.order_id == order.id, PaymentCapture.outcome == "CONFIRMED"
        )
    )
    if confirmed_capture:
        return "DUPLICATE_CAPTURE"
    try:
        async with db.begin_nested():
            return await confirm_capture(db, order, at, key)
    except CommandProblem as error:
        await db.refresh(order)
        return error.code
