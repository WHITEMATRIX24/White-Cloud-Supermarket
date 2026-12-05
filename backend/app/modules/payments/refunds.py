from dataclasses import dataclass
from datetime import UTC, datetime, timedelta
from uuid import UUID

from sqlalchemy import exists, func, or_, select
from sqlalchemy.ext.asyncio import AsyncSession
from sqlalchemy.orm import aliased

from app.core.problems import CommandProblem
from app.modules.audit.service import record_event
from app.modules.notifications.events import enqueue
from app.modules.orders.adjustments import cancellation_value
from app.modules.orders.lifecycle import _exception
from app.modules.orders.models import Order, OrderItem
from app.modules.payments.models import (
    PaymentCapture,
    RefundAttempt,
    RefundItemAllocation,
    RefundRequest,
)
from app.modules.payments.providers import HostedPaymentProvider, RefundObservation

RETRY_INTERVAL = timedelta(minutes=1)


async def request_refund(
    db: AsyncSession,
    store_id: UUID,
    capture_id: UUID,
    amount: int,
    reason: str,
    key: UUID,
    actor: UUID,
    *,
    items: dict[UUID, int],
    authority_limit: int | None,
) -> RefundRequest:
    capture = await db.scalar(
        select(PaymentCapture)
        .join(Order, Order.id == PaymentCapture.order_id)
        .where(PaymentCapture.id == capture_id, Order.store_id == store_id)
        .with_for_update(of=PaymentCapture, key_share=True)
    )
    if capture is None:
        raise CommandProblem(404, "PAYMENT_CAPTURE_NOT_FOUND")
    prior = await db.scalar(
        select(RefundRequest).where(
            RefundRequest.capture_id == capture.id, RefundRequest.request_id == key
        )
    )
    if prior:
        allocations = await db.execute(
            select(RefundItemAllocation.order_item_id, RefundItemAllocation.amount_paise).where(
                RefundItemAllocation.refund_id == prior.id
            )
        )
        if (prior.amount_paise, prior.reason, dict(allocations.all())) != (amount, reason, items):
            raise CommandProblem(409, "REFUND_REQUEST_ID_REUSED")
        return prior
    reserved = await db.scalar(
        select(func.coalesce(func.sum(RefundRequest.amount_paise), 0)).where(
            RefundRequest.capture_id == capture.id
        )
    )
    if amount <= 0 or reserved + amount > capture.amount_paise:
        raise CommandProblem(409, "REFUND_AMOUNT_EXCEEDS_CAPTURE")
    if authority_limit is not None and reserved + amount > authority_limit:
        raise CommandProblem(403, "REFUND_REQUIRES_SUPER_ADMIN")
    if capture.currency != "INR":
        raise CommandProblem(409, "REFUND_CURRENCY_REVIEW_REQUIRED")
    await _validate_refund_items(db, capture, amount, reason, items)
    refund = RefundRequest(
        capture_id=capture.id, request_id=key, amount_paise=amount, reason=reason
    )
    db.add(refund)
    await db.flush()
    db.add_all(
        RefundItemAllocation(refund_id=refund.id, order_item_id=item_id, amount_paise=value)
        for item_id, value in items.items()
    )
    record_event(
        db,
        action="payments.refund.request",
        outcome="SUCCESS",
        target_type="refund_request",
        target_id=refund.id,
        actor_user_id=actor,
        store_id=store_id,
        request_id=key,
        facts={"capture_id": str(capture.id), "amount_paise": str(amount), "reason": reason},
    )
    order = await db.get(Order, capture.order_id)
    enqueue(
        db,
        aggregate_type="refund",
        aggregate_id=refund.id,
        version=1,
        event_type="REFUND_INITIATED",
        customer=order.customer_id,
        store=order.store_id,
        public_ref=order.public_ref,
    )
    return refund


async def _validate_refund_items(
    db: AsyncSession,
    capture: PaymentCapture,
    amount: int,
    reason: str,
    items: dict[UUID, int],
) -> None:
    order = await db.get(Order, capture.order_id)
    if reason == "ORDER_CANCELLED" and order.status != "CANCELLED":
        raise CommandProblem(409, "REFUND_ORDER_NOT_CANCELLED")
    if reason == "SHORTAGE" and not items:
        raise CommandProblem(422, "REFUND_ITEMS_REQUIRED")
    if sum(items.values()) > amount:
        raise CommandProblem(409, "REFUND_ITEM_TOTAL_EXCEEDS_REQUEST")
    if not items:
        return
    order_items = await db.scalars(
        select(OrderItem).where(OrderItem.order_id == order.id, OrderItem.id.in_(items))
    )
    order_items = {item.id: item for item in order_items}
    if set(order_items) != set(items):
        raise CommandProblem(404, "REFUND_ORDER_ITEM_NOT_FOUND")
    allocated = await db.execute(
        select(RefundItemAllocation.order_item_id, func.sum(RefundItemAllocation.amount_paise))
        .join(RefundRequest, RefundRequest.id == RefundItemAllocation.refund_id)
        .where(
            RefundRequest.capture_id == capture.id, RefundItemAllocation.order_item_id.in_(items)
        )
        .group_by(RefundItemAllocation.order_item_id)
    )
    totals = dict(allocated.all())
    for item_id, value in items.items():
        item = order_items[item_id]
        limit = item.gross_paise
        if reason == "SHORTAGE":
            limit = cancellation_value(order, item, item.cancelled_quantity)
        if value <= 0 or totals.get(item_id, 0) + value > limit:
            raise CommandProblem(409, "REFUND_ITEM_AMOUNT_EXCEEDS_ELIGIBLE")


@dataclass(frozen=True)
class RefundWork:
    refund_id: UUID
    payment_id: str
    amount: int
    currency: str
    remote_id: str | None
    lease: datetime


async def due_refunds(db: AsyncSession, provider: str, at: datetime) -> list[UUID]:
    inflight = aliased(RefundRequest)
    return list(
        await db.scalars(
            select(RefundRequest.id)
            .join(PaymentCapture, PaymentCapture.id == RefundRequest.capture_id)
            .outerjoin(RefundAttempt, RefundAttempt.refund_id == RefundRequest.id)
            .where(
                PaymentCapture.provider == provider,
                or_(
                    (RefundRequest.state == "REQUESTED")
                    & ~exists().where(
                        inflight.capture_id == RefundRequest.capture_id,
                        inflight.state == "PROCESSING",
                    ),
                    (RefundRequest.state == "PROCESSING")
                    & (RefundAttempt.last_tried_at <= at - RETRY_INTERVAL),
                ),
            )
            .order_by(RefundRequest.created_at, RefundRequest.id)
            .limit(50)
        )
    )


async def claim_refund(
    db: AsyncSession, refund_id: UUID, provider: str, at: datetime
) -> RefundWork | None:
    refund = await db.get(RefundRequest, refund_id)
    if refund is None:
        return None
    capture = await db.get(PaymentCapture, refund.capture_id, with_for_update={"key_share": True})
    await db.refresh(refund)
    if capture.provider != provider or refund.state not in {"REQUESTED", "PROCESSING"}:
        return None
    attempt = await db.get(RefundAttempt, refund.id)
    if attempt is not None and attempt.last_tried_at > at - RETRY_INTERVAL:
        return None
    other = await db.scalar(
        select(RefundRequest.id).where(
            RefundRequest.capture_id == capture.id,
            RefundRequest.state == "PROCESSING",
            RefundRequest.id != refund.id,
        )
    )
    if other:
        return None
    refund.state = "PROCESSING"
    if attempt is None:
        attempt = RefundAttempt(refund_id=refund.id, provider=provider, tries=0, last_tried_at=at)
        db.add(attempt)
    attempt.tries += 1
    attempt.last_tried_at = at
    await db.flush()
    return RefundWork(
        refund.id,
        capture.remote_payment_id,
        refund.amount_paise,
        capture.currency,
        attempt.remote_refund_id,
        at,
    )


async def process_refunds(session_factory, provider: HostedPaymentProvider) -> int:
    async with session_factory.begin() as db:
        candidates = await due_refunds(db, provider.name, datetime.now(UTC))
    applied = 0
    for refund_id in candidates:
        async with session_factory.begin() as db:
            work = await claim_refund(db, refund_id, provider.name, datetime.now(UTC))
        if work is None:
            continue
        try:
            observation = (
                await provider.lookup_refund(work.payment_id, work.remote_id)
                if work.remote_id
                else await provider.create_refund(work.payment_id, work.amount, work.refund_id)
            )
        except CommandProblem as error:
            async with session_factory.begin() as db:
                await _record_result(db, work, None, error.code)
        else:
            async with session_factory.begin() as db:
                await _record_result(db, work, observation, None)
            applied += 1
    return applied


async def _record_result(
    db: AsyncSession, work: RefundWork, observation: RefundObservation | None, error: str | None
) -> None:
    refund = await db.get(RefundRequest, work.refund_id)
    capture = await db.get(PaymentCapture, refund.capture_id, with_for_update={"key_share": True})
    await db.refresh(refund)
    attempt = await db.get(RefundAttempt, work.refund_id)
    if refund.state != "PROCESSING" or attempt.last_tried_at != work.lease:
        return
    if observation is None:
        attempt.last_error = error
        if attempt.tries >= 5:
            order = await db.get(Order, capture.order_id)
            await _exception(db, order, "PAYMENT_REFUND_STALE", refund.id, refund.request_id)
        return
    already_linked = await db.scalar(
        select(RefundAttempt.refund_id).where(
            RefundAttempt.provider == capture.provider,
            RefundAttempt.remote_refund_id == observation.id,
            RefundAttempt.refund_id != refund.id,
        )
    )
    if (
        observation.payment_id != work.payment_id
        or observation.amount != work.amount
        or observation.currency != work.currency
        or (work.remote_id is not None and observation.id != work.remote_id)
        or already_linked is not None
    ):
        attempt.last_error = "REFUND_PROVIDER_MISMATCH"
        refund.state = "REVIEW"
        order = await db.get(Order, capture.order_id)
        await _exception(db, order, "REFUND_PROVIDER_MISMATCH", refund.id, refund.request_id)
        return
    attempt.remote_refund_id = observation.id
    attempt.provider_status = observation.status
    attempt.last_error = None
    if observation.status == "processed":
        refund.state = "SETTLED"
    elif observation.status == "failed":
        refund.state = "REVIEW"
    order = await db.get(Order, capture.order_id)
    if refund.state == "SETTLED":
        enqueue(
            db,
            aggregate_type="refund",
            aggregate_id=refund.id,
            version=2,
            event_type="REFUND_SETTLED",
            customer=order.customer_id,
            store=order.store_id,
            public_ref=order.public_ref,
        )
    elif refund.state == "REVIEW":
        await _exception(db, order, "PAYMENT_REFUND_FAILED", refund.id, refund.request_id)
    record_event(
        db,
        action="payments.refund.observe",
        outcome="SUCCESS" if refund.state != "REVIEW" else "DENIED",
        target_type="refund_request",
        target_id=refund.id,
        store_id=order.store_id,
        request_id=refund.request_id,
        facts={"state": refund.state, "provider_status": observation.status},
    )
