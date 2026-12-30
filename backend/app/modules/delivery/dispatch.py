from datetime import UTC, datetime
from uuid import UUID, uuid4

from pydantic import BaseModel, ConfigDict
from sqlalchemy import func, select
from sqlalchemy.ext.asyncio import AsyncSession

from app.core.problems import CommandProblem
from app.modules.audit.service import record_event
from app.modules.delivery.models import (
    DeliveryAttempt,
    DeliveryTask,
    DispatchBagScan,
    DispatchLine,
    RiderAssignmentEvent,
)
from app.modules.delivery_capacity.allocations import live_capacity
from app.modules.fulfilment.models import OrderBag, PickScan, PickTask
from app.modules.fulfilment.packing import bag_event, picked_allocations
from app.modules.identity.authorization import ActorContext, PermissionCode, has_permission
from app.modules.inventory.custody import lock_custody, record_movement
from app.modules.inventory.reservation_models import ReservationAllocation, ReservationLine
from app.modules.inventory.reservations import (
    active_stock,
    live_reservation,
    lock_reservation_skus,
    unsafe_stock,
)
from app.modules.notifications.events import staff_notice
from app.modules.orders.carts import Body, EditRevision
from app.modules.orders.checkout import OrderRef, append_history
from app.modules.orders.lifecycle import lock_order, order_items
from app.modules.orders.models import Order
from app.modules.orders.packs import OrderedPack


class RiderInput(Body):
    rider_id: UUID


class DeliveryTaskView(BaseModel):
    model_config = ConfigDict(from_attributes=True)
    id: UUID
    order_id: UUID
    store_id: UUID
    rider_id: UUID | None
    state: str


class AttemptView(BaseModel):
    model_config = ConfigDict(from_attributes=True)
    id: UUID
    task_id: UUID
    rider_id: UUID
    number: int
    state: str


class BagScanView(BaseModel):
    bag_id: UUID
    attempt_id: UUID


class RiderAddress(BaseModel):
    recipient_name: str
    building: str
    street: str
    locality: str
    landmark: str | None = None
    city: str
    state: str
    postal_code: str
    delivery_instructions: str | None = None
    contact_phone: str | None = None


class CollectedPayment(BaseModel):
    model_config = ConfigDict(from_attributes=True)
    method: str
    amount_paise: int
    collected_at: datetime


class DispatchWork(DeliveryTaskView):
    packs: list[OrderedPack] = []
    order_revision: int
    attempt: AttemptView | None
    outstanding_bags: int
    address: RiderAddress | None
    collection_due_paise: int | None
    order_status: str
    last_attempt: AttemptView | None
    collection_state: str | None
    collected_payment: CollectedPayment | None
    exceptions: list[str]
    bags_returned: int
    reattempt_available: bool


async def locked_delivery(
    db: AsyncSession, store_id: UUID, task_id: UUID
) -> tuple[DeliveryTask, Order]:
    scoped = await db.scalar(
        select(DeliveryTask).where(DeliveryTask.id == task_id, DeliveryTask.store_id == store_id)
    )
    if scoped is None:
        raise CommandProblem(404, "DELIVERY_TASK_NOT_FOUND")
    order = await lock_order(db, scoped.order_id, store_id)
    task = await db.get(DeliveryTask, task_id, with_for_update=True, populate_existing=True)
    return task, order


async def active_attempt(db: AsyncSession, task: DeliveryTask) -> DeliveryAttempt | None:
    return await db.scalar(
        select(DeliveryAttempt).where(
            DeliveryAttempt.task_id == task.id,
            DeliveryAttempt.state.in_(("ACCEPTED", "OUT_FOR_DELIVERY")),
        )
    )


async def require_rider(
    db: AsyncSession,
    task: DeliveryTask,
    actor: ActorContext,
    permission: PermissionCode = PermissionCode.DELIVERY_COMPLETE,
) -> None:
    if task.rider_id != actor.user_id or not await has_permission(
        db, actor, permission, store_id=task.store_id, resource_user_id=task.rider_id
    ):
        raise CommandProblem(403, "DELIVERY_RIDER_SCOPE_DENIED")


def audit_assignment(
    db: AsyncSession, task: DeliveryTask, actor: UUID | None, key: UUID, action: str
) -> None:
    db.add(
        RiderAssignmentEvent(
            task_id=task.id, rider_id=task.rider_id, actor_id=actor, request_id=key, action=action
        )
    )
    record_event(
        db,
        action=f"delivery.assignment.{action.lower()}",
        outcome="SUCCESS",
        target_type="delivery_task",
        target_id=task.id,
        actor_user_id=actor,
        store_id=task.store_id,
        request_id=key,
        facts={"rider_id": str(task.rider_id)},
    )


async def assign_rider(
    db: AsyncSession, store: UUID, task_id: UUID, actor: UUID | None, key: UUID, body: RiderInput
) -> DeliveryTaskView:
    task, order = await locked_delivery(db, store, task_id)
    if actor is None and (task.state != "QUEUED" or task.rider_id is not None):
        raise CommandProblem(409, "DELIVERY_TASK_NOT_ASSIGNABLE")
    if task.state not in {"QUEUED", "ASSIGNED"} or order.status != "PACKED" or order.safety_blocked:
        raise CommandProblem(409, "DELIVERY_TASK_NOT_ASSIGNABLE")
    if not await has_permission(
        db,
        ActorContext(body.rider_id),
        PermissionCode.DELIVERY_COMPLETE,
        store_id=store,
        resource_user_id=body.rider_id,
    ):
        raise CommandProblem(409, "RIDER_NOT_ELIGIBLE")
    action = "REASSIGNED" if task.rider_id and task.rider_id != body.rider_id else "ASSIGNED"
    if task.rider_id != body.rider_id:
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
    audit_assignment(db, task, actor, key, "AUTO_ASSIGNED" if actor is None else action)
    return DeliveryTaskView.model_validate(task)


async def accept_task(
    db: AsyncSession, store: UUID, task_id: UUID, actor: ActorContext, key: UUID
) -> AttemptView:
    task, order = await locked_delivery(db, store, task_id)
    await require_rider(db, task, actor)
    if (
        task.state != "ASSIGNED"
        or order.status not in {"PACKED", "DELIVERY_FAILED"}
        or order.safety_blocked
    ):
        raise CommandProblem(409, "DELIVERY_TASK_NOT_ACCEPTABLE")
    number = await db.scalar(
        select(func.max(DeliveryAttempt.number)).where(DeliveryAttempt.task_id == task.id)
    )
    attempt = DeliveryAttempt(task_id=task.id, rider_id=actor.user_id, number=(number or 0) + 1)
    db.add(attempt)
    task.state = "ACCEPTED"
    audit_assignment(db, task, actor.user_id, key, "ACCEPTED")
    await db.flush()
    return AttemptView.model_validate(attempt)


async def _packed_task(db: AsyncSession, order: Order) -> PickTask:
    task = await db.scalar(select(PickTask).where(PickTask.order_id == order.id))
    if task is None or task.state != "PACKED":
        raise CommandProblem(409, "PACKED_PICK_TASK_REQUIRED")
    return task


async def scan_dispatch_bag(
    db: AsyncSession, store: UUID, task_id: UUID, actor: ActorContext, key: UUID, label: str
) -> BagScanView:
    task, order = await locked_delivery(db, store, task_id)
    await require_rider(db, task, actor)
    attempt = await active_attempt(db, task)
    if (
        attempt is None
        or attempt.state != "ACCEPTED"
        or order.status not in {"PACKED", "DELIVERY_FAILED"}
        or order.safety_blocked
    ):
        raise CommandProblem(409, "DELIVERY_TASK_NOT_READY")
    packing = await _packed_task(db, order)
    bag = await db.scalar(
        select(OrderBag).where(OrderBag.task_id == packing.id, OrderBag.label_code == label)
    )
    expected = "SEALED" if order.status == "PACKED" else "DISPATCHED"
    if bag is None or bag.state != expected:
        raise CommandProblem(404, "DELIVERY_BAG_NOT_FOUND")
    prior = await db.get(DispatchBagScan, (attempt.id, bag.id))
    if prior is None:
        db.add(DispatchBagScan(attempt_id=attempt.id, bag_id=bag.id, request_id=key))
        bag_event(db, bag, actor.user_id, key, "DISPATCH_SCAN")
    return BagScanView(bag_id=bag.id, attempt_id=attempt.id)


async def dispatch(
    db: AsyncSession,
    store: UUID,
    task_id: UUID,
    actor: ActorContext,
    key: UUID,
    body: EditRevision,
) -> OrderRef:
    task, order = await locked_delivery(db, store, task_id)
    await require_rider(db, task, actor)
    attempt = await active_attempt(db, task)
    if (
        attempt is None
        or attempt.state != "ACCEPTED"
        or order.safety_blocked
        or order.status not in {"PACKED", "DELIVERY_FAILED"}
    ):
        raise CommandProblem(409, "DELIVERY_TASK_NOT_DISPATCHABLE")
    if order.revision != body.expected_revision:
        raise CommandProblem(409, "ORDER_REVISION_CONFLICT")
    packed = await _packed_task(db, order)
    expected = "SEALED" if order.status == "PACKED" else "DISPATCHED"
    bags = list(
        await db.scalars(
            select(OrderBag).where(OrderBag.task_id == packed.id, OrderBag.state == expected)
        )
    )
    scanned = set(
        await db.scalars(
            select(DispatchBagScan.bag_id).where(DispatchBagScan.attempt_id == attempt.id)
        )
    )
    if not bags or any(bag.id not in scanned for bag in bags):
        raise CommandProblem(409, "DISPATCH_BAGS_MISSING")
    now = datetime.now(UTC)
    if order.status == "PACKED":
        await _dispatch_custody(db, order, packed, attempt, now, actor.user_id, key)
        for bag in bags:
            bag.state = "DISPATCHED"
            bag_event(db, bag, actor.user_id, key, "DISPATCH")
    elif await unsafe_dispatched_stock(db, order, now):
        raise CommandProblem(409, "DISPATCH_STOCK_INELIGIBLE")
    previous = order.status
    order.status = task.state = attempt.state = "OUT_FOR_DELIVERY"
    order.revision += 1
    order.updated_at = attempt.dispatched_at = now
    append_history(db, order, previous, "RIDER_DISPATCHED", key, actor.user_id)
    await db.flush()
    return OrderRef.model_validate(order)


async def _dispatch_custody(
    db: AsyncSession,
    order: Order,
    task: PickTask,
    attempt: DeliveryAttempt,
    now: datetime,
    actor: UUID,
    key: UUID,
) -> None:
    capacity = await live_capacity(db, order.id)
    reservation = await live_reservation(db, order.id)
    if (
        capacity is None
        or capacity[0].state != "CONSUMED"
        or reservation is None
        or reservation.state != "FIRM"
    ):
        raise CommandProblem(409, "DISPATCH_CUSTODY_RECONCILIATION_REQUIRED")
    if capacity[1].ends_at <= now or capacity[1].status != "OPEN":
        raise CommandProblem(409, "DELIVERY_WINDOW_UNAVAILABLE")
    items = await order_items(db, order.id)
    await lock_reservation_skus(db, (item.sku_id for item in items))
    if await active_stock(db, reservation.id):
        raise CommandProblem(409, "DISPATCH_CUSTODY_RECONCILIATION_REQUIRED")
    picked = await picked_allocations(db, task.id)
    if not picked or await unsafe_stock(
        db,
        order.store_id,
        [(line, allocation) for _, line, allocation in picked],
        now,
        fulfil_at=capacity[1].starts_at,
    ):
        raise CommandProblem(409, "DISPATCH_STOCK_INELIGIBLE")
    for scan, _, allocation in picked:
        stock = await lock_custody(db, order.store_id, allocation.lot_id, sku_locked=True)
        location = stock.location(allocation.bin_id)
        qty = scan.in_custody
        if location.picked_for_orders < qty:
            raise CommandProblem(409, "DISPATCH_CUSTODY_RECONCILIATION_REQUIRED")
        before = stock.snapshot()
        stock.change(location, "picked_for_orders", -qty)
        stock.change(location, "physical_on_hand", -qty)
        movement = await record_movement(
            db,
            stock,
            before,
            kind="DISPATCH",
            reason="RIDER_DISPATCH",
            request_id=key,
            operation_id=uuid4(),
            actor_id=actor,
        )
        scan.dispatched += qty
        db.add(
            DispatchLine(
                pick_scan_id=scan.id, attempt_id=attempt.id, movement_id=movement, quantity=qty
            )
        )
    reservation.state = "CLOSED"
    reservation.closed_at = now


async def unsafe_dispatched_stock(
    db: AsyncSession, order: Order, at: datetime
) -> list[tuple[ReservationLine, ReservationAllocation]]:
    await lock_reservation_skus(db, (item.sku_id for item in await order_items(db, order.id)))
    result = await db.execute(
        select(ReservationLine, ReservationAllocation)
        .join(ReservationAllocation, ReservationAllocation.line_id == ReservationLine.id)
        .join(PickScan, PickScan.allocation_id == ReservationAllocation.id)
        .join(DispatchLine, DispatchLine.pick_scan_id == PickScan.id)
        .where(ReservationLine.order_id == order.id)
    )
    return await unsafe_stock(
        db, order.store_id, [(line, allocation) for line, allocation in result], at, fulfil_at=at
    )
