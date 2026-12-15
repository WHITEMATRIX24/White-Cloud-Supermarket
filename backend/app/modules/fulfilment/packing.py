import json
from collections import Counter
from datetime import UTC, datetime
from uuid import UUID, uuid4

from pydantic import BaseModel, ConfigDict, Field
from sqlalchemy import func, select
from sqlalchemy.dialects.postgresql import insert
from sqlalchemy.ext.asyncio import AsyncSession

from app.core.problems import CommandProblem
from app.modules.audit.service import record_event
from app.modules.delivery.models import DeliveryTask
from app.modules.delivery_capacity.allocations import live_capacity
from app.modules.fulfilment.models import (
    BagEvent,
    BagItem,
    OrderBag,
    PickScan,
    PickTask,
)
from app.modules.fulfilment.picking import locked_task, require_picker
from app.modules.inventory.reservation_models import ReservationAllocation, ReservationLine
from app.modules.inventory.reservations import lock_reservation_skus, unsafe_stock
from app.modules.orders.carts import Body, EditRevision
from app.modules.orders.checkout import OrderRef, append_history
from app.modules.orders.lifecycle import order_items
from app.modules.orders.models import Order


class BagLabel(Body):
    label_code: str = Field(pattern=r"^[A-Z0-9-]{6,48}$")


class BagCreate(Body):
    label_code: str | None = Field(default=None, pattern=r"^[A-Z0-9-]{6,48}$")


class BagPut(Body):
    pick_scan_id: UUID
    quantity: int = Field(strict=True, ge=1, le=99)


class BagView(BaseModel):
    model_config = ConfigDict(from_attributes=True)
    id: UUID
    task_id: UUID
    label_code: str
    state: str


async def _packing_task(
    db: AsyncSession, store: UUID, task_id: UUID, actor: UUID
) -> tuple[PickTask, Order]:
    task, order = await locked_task(db, store, task_id)
    require_picker(task, actor)
    if order.status != "PICKING" or order.safety_blocked:
        raise CommandProblem(409, "ORDER_UNAVAILABLE_FOR_PACKING")
    capacity = await live_capacity(db, order.id)
    if capacity is None or capacity[1].ends_at <= datetime.now(UTC) or capacity[1].status != "OPEN":
        raise CommandProblem(409, "DELIVERY_WINDOW_UNAVAILABLE")
    return task, order


async def bag_for_task(db: AsyncSession, task: PickTask, bag_id: UUID) -> OrderBag:
    bag = await db.get(OrderBag, bag_id, with_for_update=True, populate_existing=True)
    if bag is None or bag.task_id != task.id:
        raise CommandProblem(404, "ORDER_BAG_NOT_FOUND")
    return bag


def bag_event(db: AsyncSession, bag: OrderBag, actor: UUID, key: UUID, action: str) -> None:
    db.add(BagEvent(bag_id=bag.id, actor_id=actor, request_id=key, action=action))


async def create_bag(
    db: AsyncSession, store: UUID, task_id: UUID, actor: UUID, key: UUID, body: BagCreate
) -> BagView:
    task, _ = await _packing_task(db, store, task_id, actor)
    bag_id = uuid4()
    bag = await db.scalar(
        insert(OrderBag)
        .values(
            id=bag_id, task_id=task.id, label_code=body.label_code or f"WC-{bag_id.hex.upper()}"
        )
        .on_conflict_do_nothing(index_elements=[OrderBag.label_code])
        .returning(OrderBag)
    )
    if bag is None:
        raise CommandProblem(409, "BAG_LABEL_ALREADY_USED")
    bag_event(db, bag, actor, key, "CREATE")
    return BagView.model_validate(bag)


async def add_to_bag(
    db: AsyncSession, store: UUID, task_id: UUID, bag_id: UUID, actor: UUID, key: UUID, body: BagPut
) -> BagView:
    task, _ = await _packing_task(db, store, task_id, actor)
    bag = await bag_for_task(db, task, bag_id)
    if bag.state != "OPEN":
        raise CommandProblem(409, "ORDER_BAG_NOT_OPEN")
    scan = await db.get(PickScan, body.pick_scan_id)
    if scan is None or scan.task_id != task.id:
        raise CommandProblem(404, "PICK_SCAN_NOT_FOUND")
    packed = await db.scalar(
        select(func.coalesce(func.sum(BagItem.quantity), 0))
        .join(OrderBag, OrderBag.id == BagItem.bag_id)
        .where(BagItem.pick_scan_id == scan.id, OrderBag.state != "VOIDED")
    )
    if packed + body.quantity > scan.in_custody:
        raise CommandProblem(409, "BAG_QUANTITY_EXCEEDS_PICKED")
    row = await db.get(BagItem, (bag.id, scan.id))
    if row is None:
        db.add(BagItem(bag_id=bag.id, pick_scan_id=scan.id, quantity=body.quantity))
    else:
        row.quantity += body.quantity
    bag_event(db, bag, actor, key, "ADD_ITEM")
    return BagView.model_validate(bag)


async def delete_open_bag(
    db: AsyncSession, store: UUID, task_id: UUID, bag_id: UUID, actor: UUID, key: UUID
) -> BagView:
    task, _ = await _packing_task(db, store, task_id, actor)
    bag = await bag_for_task(db, task, bag_id)
    if bag.state != "OPEN":
        raise CommandProblem(409, "ORDER_BAG_NOT_OPEN")
    contents = list(await db.scalars(select(BagItem).where(BagItem.bag_id == bag.id)))
    record_event(
        db,
        action="fulfilment.bag.delete_open",
        outcome="SUCCESS",
        target_type="order_bag",
        target_id=bag.id,
        actor_user_id=actor,
        store_id=store,
        request_id=key,
        facts={
            "released_items": json.dumps(
                [{"scan_id": str(i.pick_scan_id), "quantity": i.quantity} for i in contents]
            )
        },
    )
    # Retain immutable contents and label history. VOIDED releases packing
    # assignments; VOID_OPEN identifies bags emptied before sealing.
    bag.state = "VOIDED"
    bag_event(db, bag, actor, key, "VOID_OPEN")
    await db.flush()
    return BagView.model_validate(bag)


async def seal_bag(
    db: AsyncSession,
    store: UUID,
    task_id: UUID,
    bag_id: UUID,
    actor: UUID,
    key: UUID,
    body: BagLabel,
) -> BagView:
    task, _ = await _packing_task(db, store, task_id, actor)
    bag = await bag_for_task(db, task, bag_id)
    if bag.label_code != body.label_code:
        raise CommandProblem(409, "BAG_SCAN_MISMATCH")
    if bag.state != "OPEN":
        raise CommandProblem(409, "ORDER_BAG_NOT_OPEN")
    if not await db.scalar(select(BagItem.pick_scan_id).where(BagItem.bag_id == bag.id).limit(1)):
        raise CommandProblem(409, "ORDER_BAG_EMPTY")
    bag.state = "SEALED"
    bag_event(db, bag, actor, key, "SEAL_SCAN")
    return BagView.model_validate(bag)


async def picked_allocations(
    db: AsyncSession, task_id: UUID
) -> list[tuple[PickScan, ReservationLine, ReservationAllocation]]:
    result = await db.execute(
        select(PickScan, ReservationLine, ReservationAllocation)
        .join(ReservationAllocation, ReservationAllocation.id == PickScan.allocation_id)
        .join(ReservationLine, ReservationLine.id == ReservationAllocation.line_id)
        .where(
            PickScan.task_id == task_id, PickScan.quantity > PickScan.unpicked + PickScan.dispatched
        )
        .order_by(
            ReservationLine.sku_id, ReservationAllocation.lot_id, ReservationAllocation.bin_id
        )
    )
    return [(scan, line, allocation) for scan, line, allocation in result]


async def finish_packing(
    db: AsyncSession, store: UUID, task_id: UUID, actor: UUID, key: UUID, body: EditRevision
) -> OrderRef:
    task, order = await _packing_task(db, store, task_id, actor)
    if order.revision != body.expected_revision:
        raise CommandProblem(409, "ORDER_REVISION_CONFLICT")
    capacity = await live_capacity(db, order.id)
    if capacity is None or capacity[0].state != "CONSUMED":
        raise CommandProblem(409, "CAPACITY_RECONCILIATION_REQUIRED")
    items = await order_items(db, order.id)
    await lock_reservation_skus(db, (item.sku_id for item in items))
    picked = await picked_allocations(db, task.id)
    expected = {
        item.id: item.quantity - item.cancelled_quantity
        for item in items
        if item.quantity > item.cancelled_quantity
    }
    found: Counter[UUID] = Counter()
    scans = {}
    for scan, line, _ in picked:
        found[line.order_item_id] += scan.in_custody
        scans[scan.id] = scan.in_custody
    if not expected or expected != found:
        raise CommandProblem(409, "PICK_LINES_UNRESOLVED")
    bags = list(
        await db.scalars(
            select(OrderBag).where(OrderBag.task_id == task.id, OrderBag.state != "VOIDED")
        )
    )
    if not bags or any(bag.state != "SEALED" for bag in bags):
        raise CommandProblem(409, "ORDER_BAGS_NOT_SEALED")
    totals = await db.execute(
        select(BagItem.pick_scan_id, func.sum(BagItem.quantity))
        .where(BagItem.bag_id.in_([bag.id for bag in bags]))
        .group_by(BagItem.pick_scan_id)
    )
    if scans != dict(totals.all()):
        raise CommandProblem(409, "BAG_CONTENTS_INCOMPLETE")
    now = datetime.now(UTC)
    if await unsafe_stock(
        db,
        store,
        [(line, allocation) for _, line, allocation in picked],
        now,
        fulfil_at=capacity[1].starts_at,
    ):
        raise CommandProblem(409, "PICK_STOCK_INELIGIBLE")
    order.status = "PACKED"
    order.revision += 1
    order.updated_at = now
    task.state = "PACKED"
    append_history(db, order, "PICKING", "PACKING_COMPLETE", key, actor)
    await db.execute(
        insert(DeliveryTask)
        .values(id=uuid4(), order_id=order.id, store_id=order.store_id)
        .on_conflict_do_nothing(index_elements=[DeliveryTask.order_id])
    )
    await db.flush()
    return OrderRef.model_validate(order)
