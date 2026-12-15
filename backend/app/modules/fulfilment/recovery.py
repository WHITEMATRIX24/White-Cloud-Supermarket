"""Audited recovery of pre-dispatch fulfilment commitments."""

from collections import Counter
from datetime import UTC, datetime, timedelta

from pydantic import BaseModel, Field
from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession

from app.core.problems import CommandProblem
from app.modules.audit.service import record_event
from app.modules.delivery_capacity.allocations import (
    _event,
    assigned_window,
    commit_capacity,
    consume_capacity,
    hold_capacity,
    live_capacity,
    locked_window,
)
from app.modules.delivery_capacity.service import HORIZON, capacity_availability
from app.modules.fulfilment import cancellation, packing, picking
from app.modules.fulfilment.models import ShortPick, UnpickTask
from app.modules.inventory.reservations import (
    active_stock,
    live_reservation,
    lock_reservation_skus,
    unsafe_stock,
)
from app.modules.notifications.events import enqueue
from app.modules.orders.carts import EditRevision
from app.modules.orders.checkout import OrderRef, append_history
from app.modules.orders.lifecycle import order_items
from app.modules.platform.stores import active_store_timezone

RECOVERABLE = {"CONFIRMED", "PICKING", "PACKED"}


class Slot(BaseModel):
    starts_at: datetime
    ends_at: datetime


class RecoveryView(BaseModel):
    reasons: list[str]
    current_slot: Slot | None
    available_slots: list[Slot]
    can_reschedule: bool
    can_revalidate: bool
    can_cancel: bool


class RescheduleInput(EditRevision):
    starts_at: datetime
    customer_agreed: bool
    reason: str = Field(min_length=3, max_length=240)


async def validate_stock(db, task, order, at, fulfil_at):
    reservation = await live_reservation(db, order.id)
    if reservation is None or reservation.state != "FIRM":
        return ["RESERVATION_RECONCILIATION_REQUIRED"]
    items = await order_items(db, order.id)
    await lock_reservation_skus(db, [i.sku_id for i in items])
    outstanding = await active_stock(db, reservation.id)
    picked = await packing.picked_allocations(db, task.id)
    if await unsafe_stock(
        db,
        order.store_id,
        outstanding + [(line, alloc) for _, line, alloc in picked],
        at,
        fulfil_at=fulfil_at,
    ):
        return ["STOCK_INELIGIBLE"]
    quantities = Counter()
    for line, alloc in outstanding:
        quantities[line.order_item_id] += alloc.remaining
    for scan, line, _ in picked:
        quantities[line.order_item_id] += scan.in_custody
    if any(quantities[i.id] != i.quantity - i.cancelled_quantity for i in items):
        return ["RESERVATION_SHORTAGE"]
    if await db.scalar(
        select(ShortPick.id)
        .where(ShortPick.task_id == task.id, ShortPick.state == "UNRESOLVED")
        .limit(1)
    ):
        return ["RESERVATION_SHORTAGE"]
    if await db.scalar(
        select(UnpickTask.id)
        .where(UnpickTask.pick_task_id == task.id, UnpickTask.finished_at.is_(None))
        .limit(1)
    ):
        return ["RETURN_STOCK_REQUIRED"]
    return []


async def candidates(db, order, now):
    tz = await active_store_timezone(db, order.store_id)
    return (
        (await capacity_availability(db, order.store_id, tz, now, now + HORIZON)).windows
        if tz
        else []
    )


async def recovery_view(db: AsyncSession, task, order, *, include_slots=False) -> RecoveryView:
    now = datetime.now(UTC)
    window = await assigned_window(db, order.id)
    slot = Slot(starts_at=window.starts_at, ends_at=window.ends_at) if window else None
    reasons = []
    options = []
    active = order.status in RECOVERABLE
    if active:
        capacity = await live_capacity(db, order.id)
        if capacity is None or capacity[0].state != (
            "COMMITTED" if order.status == "CONFIRMED" else "CONSUMED"
        ):
            reasons.append("CAPACITY_RECONCILIATION_REQUIRED")
        elif window.ends_at <= now:
            reasons.append("DELIVERY_WINDOW_EXPIRED")
        elif window.status != "OPEN":
            reasons.append("DELIVERY_WINDOW_UNAVAILABLE")
        else:
            available = await candidates(db, order, now)
            if not any(c.persisted and c.persisted.id == window.id for c in available):
                reasons.append("DELIVERY_WINDOW_UNAVAILABLE")
        if window:
            reasons += await validate_stock(db, task, order, now, window.starts_at)
        if (
            include_slots
            and capacity
            and reasons
            and any(r.startswith("DELIVERY_WINDOW_") for r in reasons)
        ):
            for c in await candidates(db, order, now):
                if (
                    c.span.starts_at >= now
                    and c.span.ends_at > now + timedelta(minutes=10)
                    and c.fits(1, capacity[0].item_units)
                ):
                    options.append(Slot(starts_at=c.span.starts_at, ends_at=c.span.ends_at))
                    if len(options) >= 8:
                        break
    return RecoveryView(
        reasons=reasons,
        current_slot=slot,
        available_slots=options,
        can_reschedule=active
        and bool(options)
        and all(r.startswith("DELIVERY_WINDOW_") for r in reasons),
        can_revalidate=active and order.safety_blocked,
        can_cancel=active,
    )


def ensure_revision(order, body):
    if order.revision != body.expected_revision:
        raise CommandProblem(409, "ORDER_REVISION_CONFLICT")
    if order.status not in RECOVERABLE:
        raise CommandProblem(409, "ORDER_UNAVAILABLE_FOR_PICKING")


async def revalidate(db, store, task_id, actor, key, body):
    task, order = await picking.locked_task(db, store, task_id)
    ensure_revision(order, body)
    view = await recovery_view(db, task, order)
    if view.reasons:
        raise CommandProblem(409, view.reasons[0])
    if order.safety_blocked:
        order.safety_blocked = False
        order.revision += 1
        order.updated_at = datetime.now(UTC)
        append_history(db, order, order.status, "FULFILMENT_REVALIDATED", key, actor)
    await db.flush()
    return OrderRef.model_validate(order)


async def reschedule(db, store, task_id, actor, key, body):
    task, order = await picking.locked_task(db, store, task_id)
    ensure_revision(order, body)
    if not body.customer_agreed:
        raise CommandProblem(409, "CUSTOMER_AGREEMENT_REQUIRED")
    view = await recovery_view(db, task, order, include_slots=True)
    if not view.can_reschedule:
        raise CommandProblem(409, "RESCHEDULE_NOT_AVAILABLE")
    now = datetime.now(UTC)
    old, window = await live_capacity(db, order.id)
    candidate = next(
        (
            c
            for c in await candidates(db, order, now)
            if c.span.starts_at == body.starts_at
            and c.span.starts_at >= now
            and c.span.ends_at > now + timedelta(minutes=10)
            and c.fits(1, old.item_units)
        ),
        None,
    )
    if candidate is None:
        raise CommandProblem(409, "CAPACITY_UNAVAILABLE")
    reasons = await validate_stock(db, task, order, now, candidate.span.starts_at)
    if reasons:
        raise CommandProblem(409, reasons[0])
    replacement = await locked_window(db, store, candidate, old.item_units)
    # Transfer the existing commitment, including consumed pre-dispatch capacity.
    # Keep the original allocation row and original immutable order snapshot.
    state = old.state
    prefix = state.lower()
    if state not in {"COMMITTED", "CONSUMED"}:
        raise CommandProblem(409, "CAPACITY_RECONCILIATION_REQUIRED")
    for suffix, value in (("orders", old.orders), ("item_units", old.item_units)):
        attr = prefix + "_" + suffix
        if getattr(window, attr) < value:
            raise CommandProblem(409, "CAPACITY_RECONCILIATION_REQUIRED")
        setattr(window, attr, getattr(window, attr) - value)
    window.revision += 1
    old.state = "RELEASED"
    old.released_at = now
    _event(db, old, "release", key, actor)
    await db.flush()
    new = await hold_capacity(db, order.id, replacement, old.item_units, key, actor)
    await commit_capacity(db, new, replacement, key)
    if state == "CONSUMED":
        await consume_capacity(db, new, replacement, key, actor)
    order.safety_blocked = False
    order.revision += 1
    order.updated_at = now
    append_history(db, order, order.status, "DELIVERY_RESCHEDULED", key, actor)
    record_event(
        db,
        action="fulfilment.delivery.reschedule",
        outcome="SUCCESS",
        target_type="order",
        target_id=order.id,
        actor_user_id=actor,
        store_id=store,
        request_id=key,
        facts={
            "old_window": str(window.id),
            "new_window": str(replacement.id),
            "customer_agreed": "true",
            "reason": body.reason,
        },
    )
    enqueue(
        db,
        aggregate_type="order",
        aggregate_id=order.id,
        version=order.revision,
        event_type="DELIVERY_RESCHEDULED",
        customer=order.customer_id,
        store=store,
        public_ref=order.public_ref,
    )
    await db.flush()
    return OrderRef.model_validate(order)


async def cancel_delayed(db, store, task_id, actor, key, body):
    task, order = await picking.locked_task(db, store, task_id)
    ensure_revision(order, body)
    view = await recovery_view(db, task, order)
    if not order.safety_blocked and not view.reasons:
        raise CommandProblem(409, "NO_FULFILMENT_EXCEPTION")
    if order.status == "CONFIRMED":
        return await cancellation.complete_cancellation(
            db, order, task, actor, key, "MANAGER_DELAY_CANCELLED"
        )
    for scan, _, _ in await packing.picked_allocations(db, task.id):
        await cancellation.enqueue_unpick(db, task.id, scan, "CANCELLATION")
    previous = order.status
    order.status = "CANCEL_REQUESTED"
    order.revision += 1
    order.updated_at = datetime.now(UTC)
    append_history(db, order, previous, "MANAGER_DELAY_CANCEL_REQUESTED", key, actor)
    await db.flush()
    return OrderRef.model_validate(order)
