from datetime import UTC, datetime
from uuid import UUID, uuid4

from pydantic import BaseModel, Field
from sqlalchemy import func, select
from sqlalchemy.dialects.postgresql import insert
from sqlalchemy.ext.asyncio import AsyncSession

from app.core.problems import CommandProblem
from app.modules.assisted_orders.models import DoorCollection
from app.modules.catalogue.media_models import ProductMedia
from app.modules.catalogue.models import Sku
from app.modules.delivery.dispatch import active_attempt
from app.modules.delivery.models import DeliveryTask
from app.modules.delivery_capacity.allocations import live_capacity, release_committed_capacity
from app.modules.fulfilment.models import (
    BagEvent,
    BagItem,
    OrderBag,
    PickScan,
    PickTask,
    ShortPick,
    UnpickTask,
)
from app.modules.fulfilment.packing import bag_event, picked_allocations
from app.modules.fulfilment.picking import locked_task, require_picker
from app.modules.inventory.custody import lock_custody, record_movement
from app.modules.inventory.models import Bin, Lot
from app.modules.inventory.reservation_models import ReservationAllocation, ReservationLine
from app.modules.inventory.reservations import (
    active_stock,
    allocate_line,
    live_reservation,
    lock_reservation_skus,
    release_stock,
    unsafe_stock,
)
from app.modules.orders.adjustments import adjusted_payable, record_reduction
from app.modules.orders.carts import Body, EditRevision
from app.modules.orders.checkout import OrderRef, append_history
from app.modules.orders.lifecycle import (
    _exception,
    cancel_order,
    lock_order,
    order_items,
    owner_order,
)
from app.modules.orders.models import Order, OrderItem
from app.modules.payments.models import PaymentCapture, RefundRequest
from app.modules.payments.refunds import request_refund


class UnpickInput(Body):
    sku_id: UUID
    lot_id: UUID
    bin_id: UUID
    quantity: int = Field(strict=True, ge=1, le=99)
    bag_labels: list[str] = Field(default_factory=list, max_length=50)
    damaged: bool = Field(default=False, strict=True)


class UnpickView(BaseModel):
    id: UUID
    scan_id: UUID
    quantity: int
    reason: str
    movement_id: UUID | None


def task_view(work: UnpickTask) -> UnpickView:
    return UnpickView(
        id=work.id,
        scan_id=work.scan_id,
        quantity=work.quantity,
        reason=work.reason,
        movement_id=work.movement_id,
    )


class UnpickDetail(UnpickView):
    sku_id: UUID
    lot_id: UUID
    bin_id: UUID
    product_name: str
    sku_code: str
    batch: str
    bin_code: str
    image_id: UUID | None
    bag_labels: list[str]


async def return_bags(db: AsyncSession, scan_id: UUID) -> list[OrderBag]:
    bags = list(
        await db.scalars(
            select(OrderBag)
            .join(BagItem, BagItem.bag_id == OrderBag.id)
            .where(
                BagItem.pick_scan_id == scan_id,
                OrderBag.state.in_(("OPEN", "SEALED", "VOIDED")),
                ~select(BagEvent.id)
                .where(BagEvent.bag_id == OrderBag.id, BagEvent.action == "VOID_OPEN")
                .exists(),
            )
        )
    )
    return bags


async def return_details(db: AsyncSession, task: PickTask, work: UnpickTask) -> UnpickDetail:
    if work.pick_task_id != task.id:
        raise CommandProblem(404, "UNPICK_TASK_NOT_FOUND")
    image = (
        select(ProductMedia.id)
        .where(
            ProductMedia.store_id == task.store_id,
            ProductMedia.version_id == OrderItem.product_version_id,
            ProductMedia.state == "PUBLISHED",
        )
        .order_by(ProductMedia.display_order, ProductMedia.id)
        .limit(1)
        .scalar_subquery()
    )
    row = (
        await db.execute(
            select(
                ReservationAllocation, OrderItem.name, Sku.sku_code, Lot.batch_no, Bin.code, image
            )
            .select_from(PickScan)
            .join(ReservationAllocation, ReservationAllocation.id == PickScan.allocation_id)
            .join(ReservationLine, ReservationLine.id == ReservationAllocation.line_id)
            .join(OrderItem, OrderItem.id == ReservationLine.order_item_id)
            .join(Sku, Sku.id == ReservationAllocation.sku_id)
            .join(Lot, Lot.id == ReservationAllocation.lot_id)
            .join(Bin, Bin.id == ReservationAllocation.bin_id)
            .where(PickScan.id == work.scan_id, PickScan.task_id == task.id)
        )
    ).one_or_none()
    if row is None:
        raise CommandProblem(409, "STOCK_RECONCILIATION_REQUIRED")
    alloc, name, sku, batch, bin_code, image_id = row
    return UnpickDetail(
        **task_view(work).model_dump(),
        sku_id=alloc.sku_id,
        lot_id=alloc.lot_id,
        bin_id=alloc.bin_id,
        product_name=name,
        sku_code=sku,
        batch=batch,
        bin_code=bin_code,
        image_id=image_id,
        bag_labels=sorted(b.label_code for b in await return_bags(db, work.scan_id)),
    )


async def enqueue_unpick(db: AsyncSession, task: UUID, scan: PickScan, reason: str) -> None:
    await db.execute(
        insert(UnpickTask)
        .values(
            id=uuid4(), pick_task_id=task, scan_id=scan.id, quantity=scan.in_custody, reason=reason
        )
        .on_conflict_do_nothing(index_elements=[UnpickTask.scan_id])
    )


async def customer_cancel(
    db: AsyncSession, owner: UUID, order_id: UUID, body: EditRevision, key: UUID
) -> OrderRef:
    existing = await owner_order(db, owner, order_id)
    order = await lock_order(db, order_id, existing.store_id)
    if order.status not in {"CONFIRMED", "PICKING", "PACKED"}:
        return await cancel_order(db, owner, order_id, body, key)
    if order.revision != body.expected_revision:
        raise CommandProblem(409, "ORDER_REVISION_CONFLICT")
    task = await db.scalar(select(PickTask).where(PickTask.order_id == order.id).with_for_update())
    if task is None:
        raise CommandProblem(409, "PICK_TASK_RECONCILIATION_REQUIRED")
    if order.status == "CONFIRMED":
        return await complete_cancellation(db, order, task, owner, key, "CUSTOMER_CANCELLED")
    for scan, _, _ in await picked_allocations(db, task.id):
        await enqueue_unpick(db, task.id, scan, "CANCELLATION")
    previous = order.status
    order.status = "CANCEL_REQUESTED"
    order.revision += 1
    order.updated_at = datetime.now(UTC)
    append_history(db, order, previous, "CUSTOMER_CANCEL_REQUESTED", key, owner)
    return OrderRef.model_validate(order)


async def complete_cancellation(
    db: AsyncSession, order: Order, task: PickTask, actor: UUID, key: UUID, reason: str
) -> OrderRef:
    if await picked_allocations(db, task.id):
        raise CommandProblem(409, "UNPICK_REQUIRED")
    capacity = await live_capacity(db, order.id)
    reservation = await live_reservation(db, order.id)
    if capacity is None or reservation is None or reservation.state != "FIRM":
        raise CommandProblem(409, "RESERVATION_RECONCILIATION_REQUIRED")
    now = datetime.now(UTC)
    if capacity[0].state == "COMMITTED":
        await release_committed_capacity(db, *capacity, now, key, actor)
    elif capacity[0].state != "CONSUMED":
        raise CommandProblem(409, "CAPACITY_RECONCILIATION_REQUIRED")
    items = await order_items(db, order.id)
    await lock_reservation_skus(db, (item.sku_id for item in items))
    await release_stock(
        db,
        [allocation for _, allocation in await active_stock(db, reservation.id)],
        key,
        actor,
        reason,
    )
    for item in items:
        item.cancelled_quantity = item.quantity - item.fulfilled_quantity
    reservation.state = "RELEASED"
    reservation.closed_at = now
    previous = order.status
    order.status = "CANCELLED"
    order.revision += 1
    order.updated_at = now
    task.state = "CANCELLED"
    delivery = await db.scalar(select(DeliveryTask).where(DeliveryTask.order_id == order.id))
    if delivery:
        delivery.state = "CLOSED"
        attempt = await active_attempt(db, delivery)
        if attempt:
            attempt.state = "CANCELLED"
            attempt.completed_at = now
    amount = await adjusted_payable(db, order)
    record_reduction(db, order, actor, key, amount, "ORDER_CANCELLED")
    collection = await db.get(DoorCollection, order.id)
    if collection:
        collection.state = "VOIDED"
    else:
        capture = await db.scalar(
            select(PaymentCapture)
            .where(PaymentCapture.order_id == order.id, PaymentCapture.outcome == "CONFIRMED")
            .with_for_update(key_share=True)
        )
        if capture is None:
            raise CommandProblem(409, "CANCELLATION_PAYMENT_RECONCILIATION_REQUIRED")
        prior = await db.scalar(
            select(func.coalesce(func.sum(RefundRequest.amount_paise), 0)).where(
                RefundRequest.capture_id == capture.id
            )
        )
        remaining = capture.amount_paise - prior
        if remaining > 0:
            await request_refund(
                db,
                order.store_id,
                capture.id,
                remaining,
                "ORDER_CANCELLED",
                key,
                actor,
                items={},
                authority_limit=None,
            )
    append_history(db, order, previous, reason, key, actor)
    await db.flush()
    return OrderRef.model_validate(order)


async def finish_cancellation(
    db: AsyncSession, store: UUID, task_id: UUID, actor: UUID, key: UUID, body: EditRevision
) -> OrderRef:
    task, order = await locked_task(db, store, task_id)
    if order.status != "CANCEL_REQUESTED":
        raise CommandProblem(409, "CANCELLATION_NOT_REQUESTED")
    if order.revision != body.expected_revision:
        raise CommandProblem(409, "ORDER_REVISION_CONFLICT")
    return await complete_cancellation(db, order, task, actor, key, "CANCELLATION_APPROVED")


async def record_unpick(
    db: AsyncSession,
    store: UUID,
    task_id: UUID,
    work_id: UUID,
    actor: UUID,
    key: UUID,
    body: UnpickInput,
) -> UnpickView:
    task, order = await locked_task(db, store, task_id)
    require_picker(task, actor)
    work = await db.get(UnpickTask, work_id, with_for_update=True)
    if work is None or work.pick_task_id != task.id:
        raise CommandProblem(404, "UNPICK_TASK_NOT_FOUND")
    if work.finished_at:
        raise CommandProblem(409, "UNPICK_ALREADY_RECORDED")
    if order.status not in {"CANCEL_REQUESTED", "PICKING", "PACKED"}:
        raise CommandProblem(409, "UNPICK_ORDER_UNAVAILABLE")
    scan = await db.get(PickScan, work.scan_id)
    allocation = await db.get(ReservationAllocation, scan.allocation_id)
    line = await db.get(ReservationLine, allocation.line_id)
    if (
        (body.sku_id, body.lot_id, body.bin_id)
        != (allocation.sku_id, allocation.lot_id, allocation.bin_id)
        or body.quantity != work.quantity
        or work.quantity != scan.in_custody
    ):
        raise CommandProblem(409, "UNPICK_SCAN_MISMATCH")
    bags = await return_bags(db, scan.id)
    if {bag.label_code for bag in bags} != set(body.bag_labels):
        raise CommandProblem(409, "UNPICK_BAG_SCAN_MISMATCH")
    capacity = await live_capacity(db, order.id)
    if capacity is None:
        raise CommandProblem(409, "CAPACITY_RECONCILIATION_REQUIRED")
    await lock_reservation_skus(db, (item.sku_id for item in await order_items(db, order.id)))
    stock = await lock_custody(db, store, allocation.lot_id, sku_locked=True)
    location = stock.location(allocation.bin_id)
    if location.picked_for_orders < work.quantity:
        raise CommandProblem(409, "STOCK_RECONCILIATION_REQUIRED")
    now = datetime.now(UTC)
    blocked = body.damaged or bool(
        await unsafe_stock(db, store, [(line, allocation)], now, fulfil_at=capacity[1].starts_at)
    )
    before = stock.snapshot()
    stock.change(location, "picked_for_orders", -work.quantity)
    if blocked:
        cause = "DAMAGE" if body.damaged else "OTHER"
        stock.change(location, "blocked_on_hand", work.quantity)
        stock.classify(db, location, cause, work.quantity)
    else:
        stock.change(location, "sellable_on_hand", work.quantity)
    work.movement_id = await record_movement(
        db,
        stock,
        before,
        kind="UNPICK_TO_BLOCKED" if blocked else "UNPICK_TO_SELLABLE",
        reason=work.reason,
        request_id=key,
        operation_id=uuid4(),
        actor_id=actor,
    )
    work.finished_at, work.finished_by = now, actor
    scan.unpicked += work.quantity
    for bag in bags:
        if bag.state != "VOIDED":
            bag.state = "VOIDED"
            bag_event(db, bag, actor, key, "VOID_UNPICK")
    if order.status != "CANCEL_REQUESTED":
        missing = await allocate_line(
            db, line, work.quantity, now, capacity[1].starts_at, key, actor, allow_partial=True
        )
        if missing:
            db.add(
                ShortPick(
                    task_id=task.id,
                    allocation_id=allocation.id,
                    reported_by=actor,
                    scan_ref=work.id,
                    reason="SAFETY_HOLD",
                    missing=work.quantity,
                    still_unallocated=missing,
                    state="UNRESOLVED",
                )
            )
            await _exception(
                db, order, "PICK_SHORTAGE", line.order_item_id, key, short_units=missing
            )
        previous = order.status
        order.status, task.state = "PICKING", "PICKING"
        order.revision += 1
        order.updated_at = now
        order.safety_blocked = bool(
            await db.scalar(
                select(UnpickTask.id)
                .where(UnpickTask.pick_task_id == task.id, UnpickTask.finished_at.is_(None))
                .limit(1)
            )
        )
        append_history(db, order, previous, "PICK_SAFETY_UNPICKED", key, actor)
    return task_view(work)
