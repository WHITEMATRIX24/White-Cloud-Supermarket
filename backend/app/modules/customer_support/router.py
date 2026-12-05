from uuid import UUID

from fastapi import APIRouter, Depends
from sqlalchemy import select

from app.core.idempotency import commit_command
from app.core.problems import CommandProblem
from app.modules.catalogue.router import WRITE_ERRORS, Actor, Db, RequestId, WorkflowRoute
from app.modules.customer_support import service
from app.modules.customer_support.models import SupportCase
from app.modules.identity.address_router import Customer, private_address_response
from app.modules.identity.authorization import PermissionCode, has_permission
from app.modules.orders.models import Order
from app.modules.orders.router import Limit, _staff

router = APIRouter(
    route_class=WorkflowRoute,
    tags=["customer support"],
    responses=WRITE_ERRORS,
    dependencies=[Depends(private_address_response)],
)
MANAGER = "/manager/stores/{store_id}/support-cases"
CUSTOMER = "/customer/support-cases"


async def _check_customer(db: Db, actor: Customer) -> None:
    if not await has_permission(
        db, actor, PermissionCode.CUSTOMER_SUPPORT, resource_user_id=actor.user_id
    ):
        raise CommandProblem(403, "SUPPORT_SCOPE_DENIED")


@router.post("/orders/{order_id}/support-cases", status_code=201)
async def open_case(
    order_id: UUID, body: service.CaseInput, key: RequestId, db: Db, actor: Customer
) -> service.CaseView:
    await _check_customer(db, actor)
    return await commit_command(
        db,
        actor.user_id,
        key,
        f"support:order:{order_id}:open",
        body,
        service.CaseView,
        lambda: service.open_case(db, actor.user_id, order_id, key, body),
    )


@router.get(CUSTOMER)
async def my_cases(
    db: Db, actor: Customer, after: UUID | None = None, limit: Limit = 25
) -> list[service.CaseView]:
    await _check_customer(db, actor)
    query = select(SupportCase).where(SupportCase.customer_id == actor.user_id)
    return await _cases(db, query, after, limit)


@router.get(CUSTOMER + "/{case_id}")
async def my_case(case_id: UUID, db: Db, actor: Customer) -> service.CaseDetail:
    await _check_customer(db, actor)
    return await service.detail(db, await service.scoped_case(db, case_id, customer=actor.user_id))


@router.post(CUSTOMER + "/{case_id}/messages", status_code=201)
async def customer_message(
    case_id: UUID, body: service.MessageInput, key: RequestId, db: Db, actor: Customer
) -> service.MessageView:
    await _check_customer(db, actor)

    async def execute():
        row = await service.scoped_case(db, case_id, customer=actor.user_id, lock=True)
        return await service.message(db, row, actor.user_id, key, body.message)

    return await commit_command(
        db,
        actor.user_id,
        key,
        f"support:case:{case_id}:message",
        body,
        service.MessageView,
        execute,
    )


@router.get(MANAGER)
async def store_queue(
    store_id: UUID,
    db: Db,
    actor: Actor,
    after: UUID | None = None,
    limit: Limit = 25,
) -> list[service.CaseView]:
    await _staff(db, actor, PermissionCode.SUPPORT_DECIDE, store_id)
    query = select(SupportCase).where(SupportCase.store_id == store_id)
    return await _cases(db, query, after, limit)


@router.post("/manager/stores/{store_id}/orders/{order_id}/support-cases", status_code=201)
async def staff_open(
    store_id: UUID,
    order_id: UUID,
    body: service.CaseInput,
    key: RequestId,
    db: Db,
    actor: Actor,
) -> service.CaseView:
    await _staff(db, actor, PermissionCode.SUPPORT_DECIDE, store_id)

    async def execute():
        order = await db.get(Order, order_id)
        if order is None or order.store_id != store_id:
            raise CommandProblem(404, "ORDER_NOT_FOUND")
        return await service.open_case(
            db,
            order.customer_id,
            order_id,
            key,
            body,
            staff_actor=actor.user_id,
        )

    return await commit_command(
        db,
        actor.user_id,
        key,
        f"support:order:{order_id}:staff-open",
        body,
        service.CaseView,
        execute,
    )


async def _cases(db: Db, query, after: UUID | None, limit: int) -> list[service.CaseView]:
    if after:
        query = query.where(SupportCase.id > after)
    return [
        service.CaseView.model_validate(row)
        for row in await db.scalars(query.order_by(SupportCase.id).limit(limit))
    ]


@router.get(MANAGER + "/{case_id}")
async def store_case(store_id: UUID, case_id: UUID, db: Db, actor: Actor) -> service.CaseDetail:
    await _staff(db, actor, PermissionCode.SUPPORT_DECIDE, store_id)
    return await service.detail(
        db, await service.scoped_case(db, case_id, store=store_id), staff=True
    )


@router.post(MANAGER + "/{case_id}/messages", status_code=201)
async def staff_message(
    store_id: UUID,
    case_id: UUID,
    body: service.StaffMessageInput,
    key: RequestId,
    db: Db,
    actor: Actor,
) -> service.MessageView:
    await _staff(db, actor, PermissionCode.SUPPORT_DECIDE, store_id)

    async def execute():
        row = await service.scoped_case(db, case_id, store=store_id, lock=True)
        return await service.message(
            db, row, actor.user_id, key, body.message, internal=body.internal
        )

    return await commit_command(
        db,
        actor.user_id,
        key,
        f"support:case:{case_id}:staff-message",
        body,
        service.MessageView,
        execute,
    )


@router.post(MANAGER + "/{case_id}/state")
async def change_state(
    store_id: UUID,
    case_id: UUID,
    body: service.Transition,
    key: RequestId,
    db: Db,
    actor: Actor,
) -> service.CaseView:
    await _staff(db, actor, PermissionCode.SUPPORT_DECIDE, store_id)
    admin = await has_permission(db, actor, PermissionCode.PLATFORM_RULES)

    async def execute():
        row = await service.scoped_case(db, case_id, store=store_id, lock=True)
        return await service.transition(db, row, actor.user_id, key, body, admin=admin)

    return await commit_command(
        db, actor.user_id, key, f"support:case:{case_id}:state", body, service.CaseView, execute
    )


@router.post(MANAGER + "/{case_id}/refund", status_code=201)
async def approve_refund(
    store_id: UUID,
    case_id: UUID,
    body: service.Remedy,
    key: RequestId,
    db: Db,
    actor: Actor,
) -> service.DecisionView:
    await _staff(db, actor, PermissionCode.SUPPORT_DECIDE, store_id)
    await _staff(db, actor, PermissionCode.REFUND_DECIDE, store_id)
    admin = await has_permission(db, actor, PermissionCode.PLATFORM_RULES)
    return await commit_command(
        db,
        actor.user_id,
        key,
        f"support:case:{case_id}:refund",
        body,
        service.DecisionView,
        lambda: service.approve_remedy(
            db, store_id, case_id, actor.user_id, key, body, admin=admin
        ),
    )


@router.post(MANAGER + "/{case_id}/offline-refunds/{refund_id}/payout-evidence")
async def payout(
    store_id: UUID,
    case_id: UUID,
    refund_id: UUID,
    body: service.PayoutEvidence,
    key: RequestId,
    db: Db,
    actor: Actor,
) -> service.DecisionView:
    await _staff(db, actor, PermissionCode.REFUND_DECIDE, store_id)
    return await commit_command(
        db,
        actor.user_id,
        key,
        f"support:case:{case_id}:offline:{refund_id}",
        body,
        service.DecisionView,
        lambda: service.confirm_payout(db, store_id, case_id, refund_id, actor.user_id, key, body),
    )
