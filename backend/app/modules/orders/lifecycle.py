from collections import defaultdict
from datetime import UTC, datetime
from typing import Literal
from uuid import UUID

from sqlalchemy import case, select
from sqlalchemy.dialects.postgresql import insert
from sqlalchemy.ext.asyncio import AsyncSession

from app.core.problems import CommandProblem
from app.modules.delivery_capacity.allocations import (
    hold_capacity,
    live_capacity,
    locked_window,
    release_capacity,
)
from app.modules.delivery_capacity.service import HORIZON, capacity_availability
from app.modules.inventory.reservations import (
    active_stock,
    allocate_line,
    live_reservation,
    lock_reservation_skus,
    release_stock,
    unsafe_stock,
)
from app.modules.orders.carts import EditRevision
from app.modules.orders.checkout import OrderRef, append_history
from app.modules.orders.models import Order, OrderException, OrderItem
from app.modules.platform.stores import active_store_timezone, lock_operating_store


async def owner_order(db: AsyncSession, owner: UUID, order_id: UUID) -> Order:
    order = await db.scalar(select(Order).where(Order.customer_id == owner, Order.id == order_id))
    if order is None:
        raise CommandProblem(404, "ORDER_NOT_FOUND")
    return order


async def order_items(db: AsyncSession, order_id: UUID) -> list[OrderItem]:
    return list(
        await db.scalars(
            select(OrderItem).where(OrderItem.order_id == order_id).order_by(OrderItem.sku_id)
        )
    )


async def lock_order(db: AsyncSession, order_id: UUID, store_id: UUID) -> Order:
    await lock_operating_store(db, store_id)
    row = await db.get(Order, order_id, with_for_update={"key_share": True}, populate_existing=True)
    if row is None or row.store_id != store_id:
        raise CommandProblem(404, "ORDER_NOT_FOUND")
    return row


def _transition(
    db: AsyncSession,
    order: Order,
    state: Literal["CANCELLED", "PAYMENT_EXPIRED"],
    at: datetime,
    key: UUID,
    reason: str,
    actor: UUID | None = None,
) -> None:
    previous = order.status
    if previous == "PAYMENT_EXPIRED":
        allowed = state == "CANCELLED" and reason in {
            "LATE_PAYMENT_GRACE_ENDED",
            "LATE_PAYMENT_UNFULFILLABLE",
        }
    else:
        allowed = previous == "PENDING_PAYMENT"
    if not allowed:
        raise CommandProblem(409, "INVALID_ORDER_TRANSITION")
    order.status = state
    order.revision += 1
    order.updated_at = at
    append_history(db, order, previous, reason, key, actor)


async def _end_hold(
    db: AsyncSession,
    order: Order,
    at: datetime,
    key: UUID,
    state: Literal["PAYMENT_EXPIRED", "CANCELLED"],
    reason: str,
    actor: UUID | None = None,
) -> None:
    capacity = await live_capacity(db, order.id)
    reservation = await live_reservation(db, order.id)
    if capacity is None or reservation is None or reservation.state != "ACTIVE":
        raise CommandProblem(409, "RESERVATION_RECONCILIATION_REQUIRED")
    items = await order_items(db, order.id)
    await lock_reservation_skus(db, (item.sku_id for item in items))
    allocations = await active_stock(db, reservation.id)
    await release_stock(db, [row for _, row in allocations], key, actor, reason)
    reservation.state = "EXPIRED" if state == "PAYMENT_EXPIRED" else "RELEASED"
    reservation.closed_at = at
    await release_capacity(db, *capacity, at, key, actor)
    if state == "CANCELLED":
        for item in items:
            item.cancelled_quantity = item.quantity - item.fulfilled_quantity
    _transition(db, order, state, at, key, reason, actor)
    await db.flush()


async def cancel_order(
    db: AsyncSession,
    owner: UUID,
    order_id: UUID,
    body: EditRevision,
    key: UUID,
) -> OrderRef:
    scoped = await owner_order(db, owner, order_id)
    order = await lock_order(db, order_id, scoped.store_id)
    if order.revision != body.expected_revision:
        raise CommandProblem(409, "ORDER_REVISION_CONFLICT")
    if order.status != "PENDING_PAYMENT":
        raise CommandProblem(409, "INVALID_ORDER_TRANSITION")
    now = datetime.now(UTC)
    if now >= order.reservation_deadline:
        raise CommandProblem(409, "RESERVATION_EXPIRED")
    await _end_hold(db, order, now, key, "CANCELLED", "CUSTOMER_CANCELLED", owner)
    return OrderRef.model_validate(order)


async def _exception(
    db: AsyncSession,
    order: Order,
    code: str,
    resource: UUID,
    key: UUID,
    *,
    short_units: int | None = None,
) -> None:
    await db.execute(
        insert(OrderException)
        .values(
            order_id=order.id,
            store_id=order.store_id,
            code=code,
            resource_id=resource,
            request_id=key,
            short_units=short_units,
        )
        .on_conflict_do_nothing(constraint="uq_order_exception_scope")
    )


async def _review_safety(db: AsyncSession, order: Order, at: datetime, key: UUID) -> bool:
    capacity = await live_capacity(db, order.id)
    reservation = await live_reservation(db, order.id)
    if capacity is None or reservation is None:
        raise CommandProblem(409, "RESERVATION_RECONCILIATION_REQUIRED")
    allocation, window = capacity
    if (reservation.state, allocation.state) != (
        ("ACTIVE", "HELD") if order.status == "PENDING_PAYMENT" else ("FIRM", "COMMITTED")
    ):
        raise CommandProblem(409, "RESERVATION_RECONCILIATION_REQUIRED")
    timezone = await active_store_timezone(db, order.store_id)
    candidates = (
        (await capacity_availability(db, order.store_id, timezone, at, at + HORIZON)).windows
        if timezone
        else []
    )
    window_safe = any(
        candidate.persisted and candidate.persisted.id == window.id and window.status == "OPEN"
        for candidate in candidates
    )
    replacement = None
    if not window_safe and order.status == "PENDING_PAYMENT":
        candidate = next(
            (
                row
                for row in candidates
                if row.span.starts_at >= max(at, window.starts_at)
                and row.span.ends_at > order.reservation_deadline
                and row.fits(allocation.orders, allocation.item_units)
            ),
            None,
        )
        if candidate:
            replacement = await locked_window(db, order.store_id, candidate, allocation.item_units)
    else:
        candidate = None

    items = await order_items(db, order.id)
    await lock_reservation_skus(db, (item.sku_id for item in items))
    rows = await active_stock(db, reservation.id)
    fulfil_at = candidate.span.starts_at if candidate else window.starts_at
    unsafe = await unsafe_stock(db, order.store_id, rows, at, fulfil_at=fulfil_at)
    if window_safe and not unsafe:
        return False
    if not window_safe:
        await _exception(db, order, "CAPACITY_WINDOW_UNAVAILABLE", window.id, key)
    for _, blocked in unsafe:
        await _exception(db, order, "RESERVATION_STOCK_INELIGIBLE", blocked.lot_id, key)

    if window_safe or candidate is not None:
        try:
            async with db.begin_nested():
                if replacement:
                    await release_capacity(db, allocation, window, at, key, None)
                    await hold_capacity(db, order.id, replacement, allocation.item_units, key, None)
                quantities = defaultdict(int)
                lines = {}
                for line, row in unsafe:
                    quantities[line.id] += row.remaining
                    lines[line.id] = line
                await release_stock(
                    db, [row for _, row in unsafe], key, None, "SAFETY_REALLOCATION"
                )
                for line_id, qty in quantities.items():
                    line = lines[line_id]
                    missing = await allocate_line(
                        db,
                        line,
                        qty,
                        at,
                        fulfil_at,
                        key,
                        None,
                        allow_partial=order.status == "CONFIRMED",
                    )
                    if missing:
                        order.safety_blocked = True
                        await _exception(
                            db,
                            order,
                            "RESERVATION_SHORTAGE",
                            line.order_item_id,
                            key,
                            short_units=missing,
                        )
        except CommandProblem as error:
            if error.code not in {"STOCK_UNAVAILABLE", "CAPACITY_UNAVAILABLE"}:
                raise
        else:
            return True

    if unsafe:
        await _exception(db, order, "RESERVATION_SHORTAGE", order.id, key)
    if order.status == "PENDING_PAYMENT":
        await _end_hold(db, order, at, key, "CANCELLED", "RESERVATION_SHORTAGE")
    else:
        order.safety_blocked = True
    return True


async def maintain_order(
    db: AsyncSession,
    order_id: UUID,
    store_id: UUID,
    at: datetime,
    key: UUID,
) -> bool:
    order = await lock_order(db, order_id, store_id)
    if order.status not in {"PENDING_PAYMENT", "PAYMENT_EXPIRED", "CONFIRMED"}:
        return False
    try:
        async with db.begin_nested():
            if order.status == "PAYMENT_EXPIRED":
                if at < order.late_payment_until:
                    return False
                for item in await order_items(db, order.id):
                    item.cancelled_quantity = item.quantity - item.fulfilled_quantity
                _transition(db, order, "CANCELLED", at, key, "LATE_PAYMENT_GRACE_ENDED")
                return True
            if order.status == "PENDING_PAYMENT" and at >= order.reservation_deadline:
                await _end_hold(db, order, at, key, "PAYMENT_EXPIRED", "RESERVATION_EXPIRED")
                return True
            return await _review_safety(db, order, at, key)
    except CommandProblem:
        order = await db.get(Order, order_id, populate_existing=True)
        order.safety_blocked = True
        await _exception(db, order, "RESERVATION_RECONCILIATION_REQUIRED", order_id, key)
        return True


async def orders_for_maintenance(db: AsyncSession) -> list[tuple[UUID, UUID]]:
    rows = await db.execute(
        select(Order.id, Order.store_id)
        .where(
            Order.status.in_(("PENDING_PAYMENT", "PAYMENT_EXPIRED", "CONFIRMED")),
        )
        .order_by(
            Order.store_id,
            case((Order.status == "CONFIRMED", 0), else_=1),
            Order.confirmed_at.asc().nulls_last(),
            Order.created_at,
            Order.id,
        )
    )
    return [(row.id, row.store_id) for row in rows]
