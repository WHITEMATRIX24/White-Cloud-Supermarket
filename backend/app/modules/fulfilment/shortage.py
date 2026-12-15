from datetime import UTC, datetime
from typing import Literal
from uuid import UUID

from pydantic import BaseModel, ConfigDict
from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession

from app.core.problems import CommandProblem
from app.modules.assisted_orders.models import DoorCollection
from app.modules.audit.service import record_event
from app.modules.delivery_capacity.allocations import live_capacity
from app.modules.fulfilment.cancellation import complete_cancellation
from app.modules.fulfilment.models import ShortPick
from app.modules.fulfilment.picking import (
    PickInput,
    locked_task,
    require_picker,
    scanned_allocation,
)
from app.modules.inventory.custody import lock_custody
from app.modules.inventory.exceptions import record_safety_hold
from app.modules.inventory.reservation_models import ReservationAllocation, ReservationLine
from app.modules.inventory.reservations import (
    allocate_line,
    live_reservation,
    lock_reservation_skus,
    release_stock,
)
from app.modules.orders.adjustments import cancellation_value, record_reduction
from app.modules.orders.carts import EditRevision
from app.modules.orders.checkout import OrderRef, append_history
from app.modules.orders.lifecycle import _exception, order_items
from app.modules.payments.models import PaymentCapture
from app.modules.payments.refunds import request_refund


class ShortInput(PickInput):
    reason: Literal["MISSING", "DAMAGED", "INELIGIBLE"]


class ShortView(BaseModel):
    model_config = ConfigDict(from_attributes=True)
    id: UUID
    task_id: UUID
    allocation_id: UUID
    missing: int
    still_unallocated: int
    state: str
    reason: str | None = None
    product_name: str | None = None


async def report_short(
    db: AsyncSession, store: UUID, task_id: UUID, actor: UUID, key: UUID, body: ShortInput
) -> ShortView:
    task, order = await locked_task(db, store, task_id)
    require_picker(task, actor)
    existing = await db.scalar(
        select(ShortPick).where(ShortPick.task_id == task.id, ShortPick.scan_ref == body.scan_ref)
    )
    if existing:
        if (existing.allocation_id, existing.missing, existing.reason) != (
            body.allocation_id,
            body.quantity,
            body.reason,
        ):
            raise CommandProblem(409, "SHORT_PICK_REFERENCE_REUSED")
        return ShortView.model_validate(existing)
    if order.status not in {"CONFIRMED", "PICKING"} or order.safety_blocked:
        raise CommandProblem(409, "ORDER_UNAVAILABLE_FOR_PICKING")
    if order.revision != body.expected_revision:
        raise CommandProblem(409, "ORDER_REVISION_CONFLICT")
    capacity = await live_capacity(db, order.id)
    if capacity is None:
        raise CommandProblem(409, "CAPACITY_RECONCILIATION_REQUIRED")
    line, allocation = await scanned_allocation(db, order, body)
    if allocation.remaining != body.quantity:
        raise CommandProblem(409, "SHORT_PICK_REQUIRES_REMAINING_ALLOCATION")
    await lock_reservation_skus(db, [allocation.sku_id])
    stock = await lock_custody(db, store, allocation.lot_id, sku_locked=True)
    await record_safety_hold(db, stock.lot, "PICK_SHORTAGE", key, actor_id=actor)
    await release_stock(db, [allocation], key, actor, "PICK_SHORTAGE")
    at = datetime.now(UTC)
    missing = await allocate_line(
        db, line, body.quantity, at, capacity[1].starts_at, key, actor, allow_partial=True
    )
    row = ShortPick(
        task_id=task.id,
        allocation_id=allocation.id,
        reported_by=actor,
        scan_ref=body.scan_ref,
        reason=body.reason,
        missing=body.quantity,
        still_unallocated=missing,
        state="UNRESOLVED" if missing else "REALLOCATED",
    )
    db.add(row)
    if missing:
        await _exception(db, order, "PICK_SHORTAGE", line.order_item_id, key, short_units=missing)
    order.revision += 1
    order.updated_at = at
    append_history(db, order, order.status, "PICK_SHORT_REPORTED", key, actor)
    await db.flush()
    return ShortView.model_validate(row)


async def cancel_shortage(
    db: AsyncSession,
    store: UUID,
    task_id: UUID,
    report_id: UUID,
    actor: UUID,
    key: UUID,
    body: EditRevision,
) -> OrderRef:
    task, order = await locked_task(db, store, task_id)
    if order.status not in {"CONFIRMED", "PICKING"}:
        raise CommandProblem(409, "ORDER_UNAVAILABLE_FOR_PICKING")
    if order.revision != body.expected_revision:
        raise CommandProblem(409, "ORDER_REVISION_CONFLICT")
    report = await db.get(ShortPick, report_id, with_for_update=True)
    if report is None or report.task_id != task.id:
        raise CommandProblem(404, "SHORT_PICK_NOT_FOUND")
    if report.state != "UNRESOLVED":
        raise CommandProblem(409, "SHORT_PICK_ALREADY_RESOLVED")
    allocation = await db.get(ReservationAllocation, report.allocation_id)
    line = await db.get(ReservationLine, allocation.line_id)
    items = await order_items(db, order.id)
    item = next(item for item in items if item.id == line.order_item_id)
    previous = item.cancelled_quantity
    item.cancelled_quantity += report.still_unallocated
    if item.cancelled_quantity + item.fulfilled_quantity > item.quantity:
        raise CommandProblem(409, "SHORT_PICK_QUANTITY_RECONCILIATION_REQUIRED")
    report.state = "CANCELLED"
    report.decided_by = actor
    report.decided_at = datetime.now(UTC)
    if all(row.cancelled_quantity == row.quantity for row in items):
        return await complete_cancellation(db, order, task, actor, key, "ZERO_FULFILABLE_UNITS")
    amount = cancellation_value(order, item, item.cancelled_quantity) - cancellation_value(
        order, item, previous
    )
    record_reduction(
        db, order, actor, key, amount, "SHORTAGE", item=item, quantity=report.still_unallocated
    )
    if amount and await db.get(DoorCollection, order.id) is None:
        capture = await db.scalar(
            select(PaymentCapture).where(
                PaymentCapture.order_id == order.id, PaymentCapture.outcome == "CONFIRMED"
            )
        )
        if capture is None:
            raise CommandProblem(409, "SHORT_PICK_PAYMENT_RECONCILIATION_REQUIRED")
        await request_refund(
            db,
            store,
            capture.id,
            amount,
            "SHORTAGE",
            key,
            actor,
            items={item.id: amount},
            authority_limit=None,
        )
    order.revision += 1
    order.updated_at = report.decided_at
    append_history(db, order, order.status, "PICK_SHORT_CANCELLED", key, actor)
    await db.flush()
    return OrderRef.model_validate(order)


async def retry_shortage(
    db: AsyncSession,
    store: UUID,
    task_id: UUID,
    report_id: UUID,
    actor: UUID,
    key: UUID,
    body: EditRevision,
) -> OrderRef:
    task, order = await locked_task(db, store, task_id)
    if order.status not in {"CONFIRMED", "PICKING"} or order.safety_blocked:
        raise CommandProblem(409, "ORDER_UNAVAILABLE_FOR_PICKING")
    if order.revision != body.expected_revision:
        raise CommandProblem(409, "ORDER_REVISION_CONFLICT")
    report = await db.get(ShortPick, report_id, with_for_update=True)
    if report is None or report.task_id != task.id:
        raise CommandProblem(404, "SHORT_PICK_NOT_FOUND")
    if report.state != "UNRESOLVED" or report.still_unallocated <= 0:
        raise CommandProblem(409, "SHORT_PICK_ALREADY_RESOLVED")
    reservation = await live_reservation(db, order.id)
    capacity = await live_capacity(db, order.id)
    allocation = await db.get(ReservationAllocation, report.allocation_id)
    line = await db.get(ReservationLine, allocation.line_id)
    if reservation is None or reservation.state != "FIRM" or line.reservation_id != reservation.id:
        raise CommandProblem(409, "FIRM_RESERVATION_REQUIRED")
    if capacity is None or capacity[0].state not in {"COMMITTED", "CONSUMED"}:
        raise CommandProblem(409, "CAPACITY_RECONCILIATION_REQUIRED")
    await lock_reservation_skus(db, [allocation.sku_id])
    before = report.still_unallocated
    now = datetime.now(UTC)
    remaining = await allocate_line(
        db, line, before, now, capacity[1].starts_at, key, actor, allow_partial=True
    )
    report.still_unallocated = remaining
    if remaining == 0:
        report.state = "REALLOCATED"
        report.decided_by = actor
        report.decided_at = now
    if remaining != before:
        order.revision += 1
        order.updated_at = now
        append_history(db, order, order.status, "PICK_SHORT_REALLOCATED", key, actor)
    record_event(
        db,
        action="fulfilment.shortage.retry",
        outcome="SUCCESS",
        target_type="short_pick",
        target_id=report.id,
        actor_user_id=actor,
        store_id=store,
        request_id=key,
        facts={"allocated": str(before - remaining), "remaining": str(remaining)},
    )
    await db.flush()
    return OrderRef.model_validate(order)
