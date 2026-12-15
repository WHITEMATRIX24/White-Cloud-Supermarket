from collections import defaultdict
from datetime import datetime
from uuid import UUID, uuid5

from sqlalchemy import select

from app.modules.delivery.dispatch import unsafe_dispatched_stock
from app.modules.delivery_capacity.allocations import live_capacity
from app.modules.fulfilment.cancellation import enqueue_unpick
from app.modules.fulfilment.models import PickTask, ShortPick
from app.modules.fulfilment.packing import picked_allocations
from app.modules.inventory.reservations import (
    active_stock,
    allocate_line,
    live_reservation,
    lock_reservation_skus,
    release_stock,
    unsafe_stock,
)
from app.modules.orders.lifecycle import _exception, lock_order, order_items
from app.modules.orders.models import Order


async def maintain_fulfilment_safety(session_factory, at: datetime, key: UUID) -> None:
    async with session_factory.begin() as db:
        candidates = list(
            await db.execute(
                select(Order.id, Order.store_id)
                .where(
                    Order.status.in_(("PICKING", "PACKED", "OUT_FOR_DELIVERY", "DELIVERY_FAILED"))
                )
                .order_by(Order.store_id, Order.id)
            )
        )
    for order_id, store in candidates:
        async with session_factory.begin() as db:
            order = await lock_order(db, order_id, store)
            if order.status in {"PICKING", "PACKED"}:
                await _maintain_picks(db, order, at, uuid5(key, str(order.id)))
            elif order.status in {"OUT_FOR_DELIVERY", "DELIVERY_FAILED"}:
                await _maintain_dispatched(db, order, at, uuid5(key, str(order.id)))


async def _maintain_picks(db, order: Order, at: datetime, key: UUID) -> None:
    task = await db.scalar(select(PickTask).where(PickTask.order_id == order.id))
    capacity = await live_capacity(db, order.id)
    reservation = await live_reservation(db, order.id)
    if task is None or capacity is None or reservation is None:
        order.safety_blocked = True
        await _exception(db, order, "PICK_CUSTODY_RECONCILIATION_REQUIRED", order.id, key)
        return
    if capacity[1].ends_at <= at or capacity[1].status != "OPEN":
        order.safety_blocked = True
        await _exception(db, order, "CAPACITY_WINDOW_UNAVAILABLE", capacity[1].id, key)
    await lock_reservation_skus(db, (item.sku_id for item in await order_items(db, order.id)))
    picked = await picked_allocations(db, task.id)
    unsafe = await unsafe_stock(
        db,
        order.store_id,
        [(line, row) for _, line, row in picked],
        at,
        fulfil_at=capacity[1].starts_at,
    )
    unsafe_ids = {allocation.id for _, allocation in unsafe}
    for scan, _, allocation in picked:
        if allocation.id in unsafe_ids:
            order.safety_blocked = True
            await enqueue_unpick(db, task.id, scan, "SAFETY_HOLD")
            await _exception(db, order, "PICKED_STOCK_SAFETY_HOLD", scan.id, key)
    unsafe_reservations = await unsafe_stock(
        db,
        order.store_id,
        await active_stock(db, reservation.id),
        at,
        fulfil_at=capacity[1].starts_at,
    )
    affected = defaultdict(list)
    for line, row in unsafe_reservations:
        affected[line].append(row)
    for line, rows in affected.items():
        amount = sum(row.remaining for row in rows)
        await release_stock(db, rows, key, None, "PICK_RESERVATION_SAFETY")
        missing = await allocate_line(
            db, line, amount, at, capacity[1].starts_at, key, None, allow_partial=True
        )
        if missing:
            db.add(
                ShortPick(
                    task_id=task.id,
                    allocation_id=rows[0].id,
                    scan_ref=uuid5(key, str(line.id)),
                    reason="SAFETY_HOLD",
                    missing=amount,
                    still_unallocated=missing,
                    reported_by=task.picker_id,
                    state="UNRESOLVED",
                )
            )
            await _exception(
                db, order, "PICK_SHORTAGE", line.order_item_id, key, short_units=missing
            )


async def _maintain_dispatched(db, order: Order, at: datetime, key: UUID) -> None:
    for _, allocation in await unsafe_dispatched_stock(db, order, at):
        order.safety_blocked = True
        await _exception(db, order, "DISPATCHED_STOCK_SAFETY_HOLD", allocation.lot_id, key)
