from datetime import UTC, date, datetime
from uuid import UUID, uuid4

from pydantic import BaseModel, ConfigDict, Field
from sqlalchemy import func, select
from sqlalchemy.ext.asyncio import AsyncSession

from app.core.problems import CommandProblem
from app.modules.audit.service import record_event
from app.modules.catalogue.media_models import ProductMedia
from app.modules.catalogue.models import Sku
from app.modules.delivery_capacity.allocations import consume_capacity, live_capacity
from app.modules.fulfilment.models import (
    BagEvent,
    BagItem,
    OrderBag,
    PickScan,
    PickTask,
    PickTaskItem,
)
from app.modules.identity.authorization import ActorContext, PermissionCode, has_permission
from app.modules.inventory.custody import lock_custody, record_movement
from app.modules.inventory.models import Bin, Lot
from app.modules.inventory.reservation_models import (
    Reservation,
    ReservationAllocation,
    ReservationLine,
)
from app.modules.inventory.reservations import (
    active_stock,
    live_reservation,
    lock_reservation_skus,
    unsafe_stock,
)
from app.modules.notifications.events import staff_notice
from app.modules.orders.carts import Body, EditRevision
from app.modules.orders.checkout import append_history
from app.modules.orders.lifecycle import lock_order
from app.modules.orders.models import Order, OrderItem
from app.modules.orders.packs import OrderedPack, order_packs


async def picked_totals(db: AsyncSession, store_id: UUID) -> dict[tuple[UUID, UUID], int]:
    quantity = func.sum(PickScan.quantity - PickScan.unpicked - PickScan.dispatched)
    rows = await db.execute(
        select(ReservationAllocation.lot_id, ReservationAllocation.bin_id, quantity)
        .select_from(PickScan)
        .join(PickTask, PickTask.id == PickScan.task_id)
        .join(ReservationAllocation, ReservationAllocation.id == PickScan.allocation_id)
        .where(PickTask.store_id == store_id)
        .group_by(ReservationAllocation.lot_id, ReservationAllocation.bin_id)
        .having(quantity > 0)
    )
    return {(lot_id, bin_id): int(total) for lot_id, bin_id, total in rows}


class TaskView(BaseModel):
    model_config = ConfigDict(from_attributes=True)
    id: UUID
    order_id: UUID
    store_id: UUID
    picker_id: UUID | None
    state: str


class PlannedAllocation(BaseModel):
    combo_name: str | None = None
    id: UUID
    order_item_id: UUID
    sku_id: UUID
    lot_id: UUID
    bin_id: UUID
    remaining: int
    product_name: str
    sku_code: str
    batch: str
    bin_code: str
    expires_on: date | None
    image_id: UUID | None


class AcceptedScan(BaseModel):
    model_config = ConfigDict(from_attributes=True)
    id: UUID
    allocation_id: UUID
    quantity: int
    in_custody: int
    unpicked: int
    dispatched: int
    product_name: str | None = None
    combo_name: str | None = None
    sku_code: str | None = None
    batch: str | None = None
    bin_code: str | None = None


class PackedItem(BaseModel):
    model_config = ConfigDict(from_attributes=True)
    pick_scan_id: UUID
    quantity: int


class ExistingBag(BaseModel):
    id: UUID
    label_code: str
    state: str
    items: list[PackedItem]


class PickLineProgress(BaseModel):
    combo_name: str | None = None
    order_item_id: UUID
    name: str
    ordered: int
    cancelled: int
    picked: int


class PickWork(TaskView):
    packs: list[OrderedPack] = []
    order_status: str
    order_reference: str
    lines: list[PickLineProgress]
    order_revision: int
    allocations: list[PlannedAllocation]
    safety_blocked: bool
    blocking_reasons: list[str] = Field(default_factory=list)
    scans: list[AcceptedScan]
    bags: list[ExistingBag]


class PickInput(EditRevision):
    scan_ref: UUID
    allocation_id: UUID
    sku_id: UUID
    lot_id: UUID
    bin_id: UUID
    quantity: int = Field(strict=True, ge=1, le=99)


class AssignPicker(Body):
    picker_id: UUID


class ScanView(BaseModel):
    model_config = ConfigDict(from_attributes=True)
    id: UUID
    task_id: UUID
    allocation_id: UUID
    scan_ref: UUID
    quantity: int
    movement_id: UUID


async def enqueue_pick_task(db: AsyncSession, order: Order, items: dict[UUID, int]) -> None:
    task = PickTask(id=uuid4(), order_id=order.id, store_id=order.store_id)
    db.add(task)
    await db.flush()
    db.add_all(
        PickTaskItem(task_id=task.id, order_item_id=item, quantity=quantity)
        for item, quantity in items.items()
    )


async def scoped_task(db: AsyncSession, store_id: UUID, task_id: UUID) -> PickTask:
    task = await db.scalar(
        select(PickTask).where(PickTask.id == task_id, PickTask.store_id == store_id)
    )
    if task is None:
        raise CommandProblem(404, "PICK_TASK_NOT_FOUND")
    return task


async def locked_task(db: AsyncSession, store_id: UUID, task_id: UUID) -> tuple[PickTask, Order]:
    scoped = await scoped_task(db, store_id, task_id)
    order = await lock_order(db, scoped.order_id, store_id)
    task = await db.get(PickTask, task_id, with_for_update=True, populate_existing=True)
    return task, order


async def work_view(db: AsyncSession, task: PickTask) -> PickWork:
    order = await db.get(Order, task.order_id)
    firm_id = await db.scalar(
        select(Reservation.id).where(Reservation.order_id == order.id, Reservation.state == "FIRM")
    )
    allocations = await active_stock(db, firm_id) if firm_id else []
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
    scans = (
        await db.scalars(
            select(PickScan)
            .where(PickScan.task_id == task.id)
            .order_by(PickScan.created_at, PickScan.id)
        )
    ).all()
    allocation_ids = {row.id for _, row in allocations} | {scan.allocation_id for scan in scans}
    labels = {
        row[0]: tuple(row[1:])
        for row in await db.execute(
            select(
                ReservationAllocation.id,
                OrderItem.name,
                Sku.sku_code,
                Lot.batch_no,
                Bin.code,
                Lot.expires_on,
                image,
                OrderItem.combo_name,
            )
            .select_from(ReservationAllocation)
            .join(ReservationLine, ReservationLine.id == ReservationAllocation.line_id)
            .join(OrderItem, OrderItem.id == ReservationLine.order_item_id)
            .join(Sku, Sku.id == ReservationAllocation.sku_id)
            .join(Lot, Lot.id == ReservationAllocation.lot_id)
            .join(Bin, Bin.id == ReservationAllocation.bin_id)
            .where(ReservationAllocation.id.in_(allocation_ids))
        )
    }
    bag_rows = await db.execute(
        select(OrderBag, BagItem)
        .outerjoin(BagItem, BagItem.bag_id == OrderBag.id)
        .where(
            OrderBag.task_id == task.id,
            ~select(BagEvent.id)
            .where(BagEvent.bag_id == OrderBag.id, BagEvent.action == "VOID_OPEN")
            .exists(),
        )
        .order_by(OrderBag.created_at, OrderBag.id, BagItem.pick_scan_id)
    )
    bags: dict[UUID, ExistingBag] = {}
    for bag, item in bag_rows:
        if bag.id not in bags:
            bags[bag.id] = ExistingBag(
                id=bag.id, label_code=bag.label_code, state=bag.state, items=[]
            )
        if item is not None:
            bags[bag.id].items.append(PackedItem.model_validate(item))
    picked_by_item = dict(
        (
            await db.execute(
                select(
                    ReservationLine.order_item_id, func.sum(PickScan.quantity - PickScan.unpicked)
                )
                .select_from(PickScan)
                .join(ReservationAllocation, ReservationAllocation.id == PickScan.allocation_id)
                .join(ReservationLine, ReservationLine.id == ReservationAllocation.line_id)
                .where(PickScan.task_id == task.id)
                .group_by(ReservationLine.order_item_id)
            )
        ).all()
    )
    order_lines = list(
        await db.scalars(
            select(OrderItem).where(OrderItem.order_id == order.id).order_by(OrderItem.id)
        )
    )
    from app.modules.fulfilment.recovery import recovery_view

    recovery = await recovery_view(db, task, order)
    return PickWork(
        packs=await order_packs(db, order),
        blocking_reasons=recovery.reasons,
        order_status=order.status,
        order_reference=order.public_ref,
        lines=[
            PickLineProgress(
                order_item_id=i.id,
                name=i.name,
                combo_name=i.combo_name,
                ordered=i.quantity,
                cancelled=i.cancelled_quantity,
                picked=int(picked_by_item.get(i.id, 0)),
            )
            for i in order_lines
        ],
        **TaskView.model_validate(task).model_dump(),
        order_revision=order.revision,
        safety_blocked=(order.safety_blocked and order.status not in {"CANCELLED", "DELIVERED"})
        or bool(
            recovery.reasons and any(r.startswith("DELIVERY_WINDOW_") for r in recovery.reasons)
        ),
        scans=[
            AcceptedScan.model_validate(scan).model_copy(
                update={
                    "combo_name": labels[scan.allocation_id][6],
                    **dict(
                        zip(
                            ("product_name", "sku_code", "batch", "bin_code"),
                            labels[scan.allocation_id][:4],
                            strict=True,
                        )
                    ),
                }
            )
            for scan in scans
        ],
        bags=list(bags.values()),
        allocations=[
            PlannedAllocation(
                id=row.id,
                order_item_id=line.order_item_id,
                sku_id=line.sku_id,
                lot_id=row.lot_id,
                bin_id=row.bin_id,
                remaining=row.remaining,
                product_name=name,
                combo_name=combo_name,
                sku_code=sku_code,
                batch=batch,
                bin_code=bin_code,
                expires_on=expiry,
                image_id=image_id,
            )
            for line, row in allocations
            for name, sku_code, batch, bin_code, expiry, image_id, combo_name in (labels[row.id],)
        ],
    )


async def assign(
    db: AsyncSession,
    store_id: UUID,
    task_id: UUID,
    picker_id: UUID,
    actor: UUID | None,
    key: UUID,
    *,
    manager: bool = False,
) -> TaskView:
    task, order = await locked_task(db, store_id, task_id)
    if actor is None and (task.state != "QUEUED" or task.picker_id is not None):
        raise CommandProblem(409, "PICK_TASK_ALREADY_ASSIGNED")
    if order.status != "CONFIRMED" or order.safety_blocked:
        raise CommandProblem(409, "ORDER_UNAVAILABLE_FOR_PICKING")
    if task.picker_id is not None and not manager and task.picker_id != picker_id:
        raise CommandProblem(409, "PICK_TASK_ALREADY_ASSIGNED")
    if not await has_permission(
        db, ActorContext(picker_id), PermissionCode.PICK_PACK, store_id=store_id
    ):
        raise CommandProblem(409, "PICKER_NOT_ELIGIBLE")
    if task.picker_id != picker_id:
        staff_notice(
            db,
            user=picker_id,
            store=store_id,
            event_type="PICK_ASSIGNED",
            task=task.id,
            request=key,
        )
    task.picker_id = picker_id
    task.state = "ASSIGNED"
    record_event(
        db,
        action=(
            "fulfilment.task.auto_assign"
            if actor is None
            else "fulfilment.task.assign"
            if manager
            else "fulfilment.task.claim"
        ),
        outcome="SUCCESS",
        target_type="pick_task",
        target_id=task.id,
        actor_user_id=actor,
        store_id=store_id,
        request_id=key,
        facts={"picker_id": str(picker_id)},
    )
    return TaskView.model_validate(task)


def require_picker(task: PickTask, actor: UUID) -> None:
    if task.picker_id != actor:
        raise CommandProblem(403, "PICK_TASK_NOT_ASSIGNED")


async def scanned_allocation(
    db: AsyncSession, order: Order, body: PickInput
) -> tuple[ReservationLine, ReservationAllocation]:
    firm = await live_reservation(db, order.id)
    if firm is None or firm.state != "FIRM":
        raise CommandProblem(409, "FIRM_RESERVATION_REQUIRED")
    row = await db.get(ReservationAllocation, body.allocation_id)
    if row is None:
        raise CommandProblem(404, "PICK_ALLOCATION_NOT_FOUND")
    line = await db.get(ReservationLine, row.line_id)
    if line.reservation_id != firm.id:
        raise CommandProblem(404, "PICK_ALLOCATION_NOT_FOUND")
    if (row.sku_id, row.lot_id, row.bin_id) != (body.sku_id, body.lot_id, body.bin_id):
        raise CommandProblem(409, "PICK_SCAN_MISMATCH")
    return line, row


async def record_pick(
    db: AsyncSession,
    store: UUID,
    task_id: UUID,
    actor: UUID,
    key: UUID,
    body: PickInput,
) -> ScanView:
    task, order = await locked_task(db, store, task_id)
    require_picker(task, actor)
    prior = await db.scalar(
        select(PickScan).where(PickScan.task_id == task.id, PickScan.scan_ref == body.scan_ref)
    )
    if prior:
        allocation = await db.get(ReservationAllocation, prior.allocation_id)
        if (
            allocation.id,
            allocation.sku_id,
            allocation.lot_id,
            allocation.bin_id,
            prior.quantity,
        ) != (body.allocation_id, body.sku_id, body.lot_id, body.bin_id, body.quantity):
            raise CommandProblem(409, "PICK_SCAN_REFERENCE_REUSED")
        return ScanView.model_validate(prior)
    if order.status not in {"CONFIRMED", "PICKING"} or order.safety_blocked:
        raise CommandProblem(409, "ORDER_UNAVAILABLE_FOR_PICKING")
    if order.revision != body.expected_revision:
        raise CommandProblem(409, "ORDER_REVISION_CONFLICT")
    capacity = await live_capacity(db, order.id)
    if capacity is None:
        raise CommandProblem(409, "CAPACITY_RECONCILIATION_REQUIRED")
    allocation_capacity, window = capacity
    if window.ends_at <= datetime.now(UTC) or window.status != "OPEN":
        raise CommandProblem(409, "DELIVERY_WINDOW_UNAVAILABLE")
    line, allocation = await scanned_allocation(db, order, body)
    if allocation.remaining < body.quantity:
        raise CommandProblem(409, "PICK_QUANTITY_EXCEEDS_RESERVATION")
    await lock_reservation_skus(db, [body.sku_id])
    now = datetime.now(UTC)
    if await unsafe_stock(db, store, [(line, allocation)], now, fulfil_at=window.starts_at):
        raise CommandProblem(409, "PICK_STOCK_INELIGIBLE")
    stock = await lock_custody(db, store, body.lot_id, sku_locked=True)
    location = stock.location(body.bin_id)
    if location.reserved < body.quantity or location.sellable_on_hand < body.quantity:
        raise CommandProblem(409, "STOCK_RECONCILIATION_REQUIRED")
    item = await db.scalar(
        select(PickTaskItem).where(
            PickTaskItem.task_id == task.id, PickTaskItem.order_item_id == line.order_item_id
        )
    )
    if item is None:
        raise CommandProblem(409, "PICK_TASK_RECONCILIATION_REQUIRED")
    if order.status == "CONFIRMED":
        if now >= window.ends_at:
            raise CommandProblem(409, "PICK_CAPACITY_WINDOW_ENDED")
        await consume_capacity(db, allocation_capacity, window, key, actor)
        order.status = "PICKING"
        task.state = "PICKING"
        order.revision += 1
        order.updated_at = now
        append_history(db, order, "CONFIRMED", "PICK_STARTED", key, actor)
    elif allocation_capacity.state != "CONSUMED":
        raise CommandProblem(409, "CAPACITY_RECONCILIATION_REQUIRED")
    before = stock.snapshot()
    stock.change(location, "reserved", -body.quantity)
    stock.change(location, "sellable_on_hand", -body.quantity)
    stock.change(location, "picked_for_orders", body.quantity)
    allocation.picked += body.quantity
    movement = await record_movement(
        db,
        stock,
        before,
        kind="PICK",
        reason="ORDER_PICK",
        request_id=key,
        operation_id=uuid4(),
        actor_id=actor,
    )
    scan = PickScan(
        task_id=task.id,
        task_item_id=item.id,
        allocation_id=allocation.id,
        movement_id=movement,
        picker_id=actor,
        scan_ref=body.scan_ref,
        quantity=body.quantity,
    )
    db.add(scan)
    await db.flush()
    return ScanView.model_validate(scan)
