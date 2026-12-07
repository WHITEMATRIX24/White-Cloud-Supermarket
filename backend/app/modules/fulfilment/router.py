from uuid import UUID

from fastapi import APIRouter
from sqlalchemy import or_, select

from app.core.idempotency import commit_command
from app.core.problems import CommandProblem
from app.modules.catalogue.router import WRITE_ERRORS, Actor, Db, RequestId, WorkflowRoute
from app.modules.fulfilment import cancellation, packing, picking, shortage
from app.modules.fulfilment.models import PickTask, ShortPick, UnpickTask
from app.modules.identity.authorization import PermissionCode, has_permission
from app.modules.orders.carts import Body, EditRevision
from app.modules.orders.checkout import OrderRef
from app.modules.orders.models import Order
from app.modules.orders.router import Limit, _staff

router = APIRouter(
    prefix="/fulfilment/stores/{store_id}/pick-tasks",
    tags=["fulfilment"],
    route_class=WorkflowRoute,
    responses=WRITE_ERRORS,
)


@router.get("")
async def queue(store_id: UUID, db: Db, actor: Actor, limit: Limit = 25) -> list[picking.TaskView]:
    manager = await has_permission(db, actor, PermissionCode.FULFILMENT_MONITOR, store_id=store_id)
    if not manager and not await has_permission(
        db, actor, PermissionCode.PICK_PACK, store_id=store_id
    ):
        raise CommandProblem(403, "STORE_SCOPE_DENIED")
    query = (
        select(PickTask)
        .join(Order, Order.id == PickTask.order_id)
        .where(PickTask.store_id == store_id)
    )
    if not manager:
        query = query.where(
            or_(
                PickTask.state == "QUEUED",
                (PickTask.picker_id == actor.user_id)
                & PickTask.state.in_(("ASSIGNED", "PICKING", "PACKED")),
            ),
        )
    query = query.order_by(
        PickTask.state.in_(("PACKED", "CANCELLED")),
        Order.window_start,
        PickTask.created_at,
        PickTask.id,
    )
    tasks = await db.scalars(query.limit(limit))
    return [picking.TaskView.model_validate(task) for task in tasks]


@router.get("/{task_id}")
async def task_work(store_id: UUID, task_id: UUID, db: Db, actor: Actor) -> picking.PickWork:
    manager = await has_permission(db, actor, PermissionCode.FULFILMENT_MONITOR, store_id=store_id)
    if not manager:
        await _staff(db, actor, PermissionCode.PICK_PACK, store_id)
        picking.require_picker(await picking.scoped_task(db, store_id, task_id), actor.user_id)
    task, _ = await picking.locked_task(db, store_id, task_id)
    if not manager:
        picking.require_picker(task, actor.user_id)
    return await picking.work_view(db, task)


@router.post("/{task_id}/claim")
async def claim(
    store_id: UUID, task_id: UUID, key: RequestId, db: Db, actor: Actor
) -> picking.TaskView:
    await _staff(db, actor, PermissionCode.PICK_PACK, store_id)
    return await commit_command(
        db,
        actor.user_id,
        key,
        f"pick:{task_id}:claim",
        Body(),
        picking.TaskView,
        lambda: picking.assign(db, store_id, task_id, actor.user_id, actor.user_id, key),
    )


@router.post("/{task_id}/assignment")
async def assign(
    store_id: UUID, task_id: UUID, body: picking.AssignPicker, key: RequestId, db: Db, actor: Actor
) -> picking.TaskView:
    await _staff(db, actor, PermissionCode.FULFILMENT_MONITOR, store_id)
    return await commit_command(
        db,
        actor.user_id,
        key,
        f"pick:{task_id}:assign",
        body,
        picking.TaskView,
        lambda: picking.assign(
            db, store_id, task_id, body.picker_id, actor.user_id, key, manager=True
        ),
    )


@router.post("/{task_id}/scans", status_code=201)
async def scan(
    store_id: UUID, task_id: UUID, body: picking.PickInput, key: RequestId, db: Db, actor: Actor
) -> picking.ScanView:
    await _staff(db, actor, PermissionCode.PICK_PACK, store_id)
    return await commit_command(
        db,
        actor.user_id,
        key,
        f"pick:{task_id}:scan",
        body,
        picking.ScanView,
        lambda: picking.record_pick(db, store_id, task_id, actor.user_id, key, body),
    )


@router.post("/{task_id}/bags", status_code=201)
async def bag(
    store_id: UUID, task_id: UUID, body: packing.BagCreate, key: RequestId, db: Db, actor: Actor
) -> packing.BagView:
    await _staff(db, actor, PermissionCode.PICK_PACK, store_id)
    return await commit_command(
        db,
        actor.user_id,
        key,
        f"pick:{task_id}:bag",
        body,
        packing.BagView,
        lambda: packing.create_bag(db, store_id, task_id, actor.user_id, key, body),
    )


@router.post("/{task_id}/bags/{bag_id}/items")
async def put(
    store_id: UUID,
    task_id: UUID,
    bag_id: UUID,
    body: packing.BagPut,
    key: RequestId,
    db: Db,
    actor: Actor,
) -> packing.BagView:
    await _staff(db, actor, PermissionCode.PICK_PACK, store_id)
    return await commit_command(
        db,
        actor.user_id,
        key,
        f"pick:{task_id}:bag:{bag_id}:put",
        body,
        packing.BagView,
        lambda: packing.add_to_bag(db, store_id, task_id, bag_id, actor.user_id, key, body),
    )


@router.post("/{task_id}/bags/{bag_id}/seal")
async def seal(
    store_id: UUID,
    task_id: UUID,
    bag_id: UUID,
    body: packing.BagLabel,
    key: RequestId,
    db: Db,
    actor: Actor,
) -> packing.BagView:
    await _staff(db, actor, PermissionCode.PICK_PACK, store_id)
    return await commit_command(
        db,
        actor.user_id,
        key,
        f"pick:{task_id}:bag:{bag_id}:seal",
        body,
        packing.BagView,
        lambda: packing.seal_bag(db, store_id, task_id, bag_id, actor.user_id, key, body),
    )


@router.post("/{task_id}/pack")
async def complete(
    store_id: UUID, task_id: UUID, body: EditRevision, key: RequestId, db: Db, actor: Actor
) -> OrderRef:
    await _staff(db, actor, PermissionCode.PICK_PACK, store_id)
    return await commit_command(
        db,
        actor.user_id,
        key,
        f"pick:{task_id}:pack",
        body,
        OrderRef,
        lambda: packing.finish_packing(db, store_id, task_id, actor.user_id, key, body),
    )


@router.post("/{task_id}/short-picks", status_code=201)
async def short_pick(
    store_id: UUID, task_id: UUID, body: shortage.ShortInput, key: RequestId, db: Db, actor: Actor
) -> shortage.ShortView:
    await _staff(db, actor, PermissionCode.PICK_PACK, store_id)
    return await commit_command(
        db,
        actor.user_id,
        key,
        f"pick:{task_id}:short",
        body,
        shortage.ShortView,
        lambda: shortage.report_short(db, store_id, task_id, actor.user_id, key, body),
    )


@router.get("/{task_id}/short-picks")
async def list_short(
    store_id: UUID,
    task_id: UUID,
    db: Db,
    actor: Actor,
) -> list[shortage.ShortView]:
    await _staff(db, actor, PermissionCode.FULFILMENT_MONITOR, store_id)
    task = await picking.scoped_task(db, store_id, task_id)
    rows = await db.scalars(
        select(ShortPick).where(ShortPick.task_id == task.id).order_by(ShortPick.id)
    )
    return [shortage.ShortView.model_validate(row) for row in rows]


@router.post("/{task_id}/short-picks/{report_id}/cancel")
async def cancel_shortage(
    store_id: UUID,
    task_id: UUID,
    report_id: UUID,
    body: EditRevision,
    key: RequestId,
    db: Db,
    actor: Actor,
) -> OrderRef:
    await _staff(db, actor, PermissionCode.FULFILMENT_MONITOR, store_id)
    return await commit_command(
        db,
        actor.user_id,
        key,
        f"pick:{task_id}:short:{report_id}:cancel",
        body,
        OrderRef,
        lambda: shortage.cancel_shortage(
            db, store_id, task_id, report_id, actor.user_id, key, body
        ),
    )


@router.get("/{task_id}/unpick")
async def list_unpick(
    store_id: UUID,
    task_id: UUID,
    db: Db,
    actor: Actor,
) -> list[cancellation.UnpickView]:
    await _staff(db, actor, PermissionCode.UNPICK, store_id)
    task = await picking.scoped_task(db, store_id, task_id)
    picking.require_picker(task, actor.user_id)
    rows = await db.scalars(
        select(UnpickTask)
        .where(UnpickTask.pick_task_id == task.id, UnpickTask.finished_at.is_(None))
        .order_by(UnpickTask.id)
    )
    return [cancellation.task_view(row) for row in rows]


@router.post("/{task_id}/unpick/{work_id}")
async def unpick(
    store_id: UUID,
    task_id: UUID,
    work_id: UUID,
    body: cancellation.UnpickInput,
    key: RequestId,
    db: Db,
    actor: Actor,
) -> cancellation.UnpickView:
    await _staff(db, actor, PermissionCode.UNPICK, store_id)
    return await commit_command(
        db,
        actor.user_id,
        key,
        f"pick:{task_id}:unpick:{work_id}",
        body,
        cancellation.UnpickView,
        lambda: cancellation.record_unpick(
            db, store_id, task_id, work_id, actor.user_id, key, body
        ),
    )


@router.post("/{task_id}/cancellation")
async def approve_cancellation(
    store_id: UUID, task_id: UUID, body: EditRevision, key: RequestId, db: Db, actor: Actor
) -> OrderRef:
    await _staff(db, actor, PermissionCode.FULFILMENT_MONITOR, store_id)
    return await commit_command(
        db,
        actor.user_id,
        key,
        f"pick:{task_id}:cancel",
        body,
        OrderRef,
        lambda: cancellation.finish_cancellation(db, store_id, task_id, actor.user_id, key, body),
    )
