from asyncio import to_thread
from typing import Annotated
from uuid import UUID, uuid5

from fastapi import APIRouter, Depends, File, Form, UploadFile
from sqlalchemy import select

from app.core.idempotency import commit_command
from app.core.problems import CommandProblem
from app.modules.catalogue.router import WRITE_ERRORS, Actor, Db, RequestId, WorkflowRoute
from app.modules.customer_support import returns, service
from app.modules.customer_support.models import CustomerReturn, SupportCase
from app.modules.identity.address_router import Customer, private_address_response
from app.modules.identity.authorization import PermissionCode, has_permission, is_super_admin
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
    order_id: UUID | None = None,
) -> list[service.CaseView]:
    await _staff(db, actor, PermissionCode.SUPPORT_DECIDE, store_id)
    query = select(SupportCase).where(SupportCase.store_id == store_id)
    if order_id:
        query = query.where(SupportCase.order_id == order_id)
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
async def store_case(
    store_id: UUID, case_id: UUID, db: Db, actor: Actor
) -> service.StaffCaseDetail:
    await _staff(db, actor, PermissionCode.SUPPORT_DECIDE, store_id)
    detail = await service.detail(
        db, await service.scoped_case(db, case_id, store=store_id), staff_actor=actor.user_id,
        super_admin=await is_super_admin(db, actor),
    )
    assert isinstance(detail, service.StaffCaseDetail)
    return detail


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
        scoped = await service.scoped_case(db, case_id, store=store_id)
        from app.modules.orders.lifecycle import lock_order

        await lock_order(db, scoped.order_id, store_id)
        row = await service.scoped_case(db, case_id, store=store_id, lock=True)
        if body.state == "RESOLVED" and await db.get(CustomerReturn, row.id):
            await _staff(db, actor, PermissionCode.REFUND_DECIDE, store_id)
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
    super_admin = await is_super_admin(db, actor)
    return await commit_command(
        db,
        actor.user_id,
        key,
        f"support:case:{case_id}:offline:{refund_id}",
        body,
        service.DecisionView,
        lambda: service.confirm_payout(
            db, store_id, case_id, refund_id, actor.user_id, key, body, super_admin=super_admin
        ),
    )


@router.get(MANAGER + "/{case_id}/return")
async def customer_return_plan(
    store_id: UUID, case_id: UUID, db: Db, actor: Actor
) -> returns.ReturnPlan:
    await _staff(db, actor, PermissionCode.SUPPORT_DECIDE, store_id)
    return await returns.get_plan(db, store_id, case_id)


@router.post(MANAGER + "/{case_id}/return")
async def customer_return_command(
    store_id: UUID, case_id: UUID, body: returns.ReturnCommand, key: RequestId, db: Db, actor: Actor
) -> returns.ReturnPlan:
    await _staff(db, actor, PermissionCode.SUPPORT_DECIDE, store_id)
    admin = await has_permission(db, actor, PermissionCode.PLATFORM_RULES)
    return await commit_command(
        db,
        actor.user_id,
        key,
        f"support:return:{case_id}",
        body,
        returns.ReturnPlan,
        lambda: returns.command(db, store_id, case_id, actor.user_id, key, body, admin=admin),
    )


STAFF_RETURNS = "/staff/stores/{store_id}/customer-returns"


async def _return_worker(db, actor, store_id, role):
    permission = (
        PermissionCode.DELIVERY_COMPLETE if role == "rider" else PermissionCode.RECEIPT_SUBMIT
    )
    if not await has_permission(
        db, actor, permission, store_id=store_id, resource_user_id=actor.user_id
    ):
        raise CommandProblem(403, "RETURN_STAFF_SCOPE_DENIED")


@router.get(STAFF_RETURNS + "/{role}")
async def return_staff_queue(
    store_id: UUID, role: returns.WorkerRole, db: Db, actor: Actor
) -> list[returns.StaffReturn]:
    await _return_worker(db, actor, store_id, role)
    query = (
        select(CustomerReturn, SupportCase, Order)
        .join(SupportCase, SupportCase.id == CustomerReturn.case_id)
        .join(Order, Order.id == CustomerReturn.order_id)
        .where(SupportCase.store_id == store_id)
    )
    if role == "rider":
        query = query.where(
            CustomerReturn.rider_id == actor.user_id,
            CustomerReturn.state == "APPROVED",
            CustomerReturn.mode == "PICKUP",
        )
    else:
        from sqlalchemy import and_, or_

        query = query.where(
            or_(
                CustomerReturn.state == "COLLECTED",
                and_(CustomerReturn.mode == "DROPOFF", CustomerReturn.state == "APPROVED"),
            )
        )
    result = []
    for row, case, order in await db.execute(query.order_by(CustomerReturn.created_at).limit(100)):
        plan = await returns.plan(db, case, order)
        result.append(
            returns.StaffReturn(
                case_id=row.case_id,
                reference=order.public_ref,
                address=returns.pickup_address(order) if role == "rider" else None,
                plan=plan,
            )
        )
    return result


@router.post(STAFF_RETURNS + "/{role}/{case_id}")
async def return_staff_action(
    store_id: UUID,
    role: returns.WorkerRole,
    case_id: UUID,
    body: returns.ReturnCommand,
    key: RequestId,
    db: Db,
    actor: Actor,
) -> returns.ReturnPlan:
    await _return_worker(db, actor, store_id, role)
    return await commit_command(
        db,
        actor.user_id,
        key,
        f"support:return-worker:{case_id}:{role}",
        body,
        returns.ReturnPlan,
        lambda: returns.command(db, store_id, case_id, actor.user_id, key, body, worker=role),
    )


@router.post(MANAGER + "/{case_id}/return/disposal/{scan_id}")
async def return_disposal_request(
    store_id: UUID,
    case_id: UUID,
    scan_id: UUID,
    reason: Annotated[str, Form(min_length=4, max_length=240)],
    file: Annotated[UploadFile, File()],
    key: RequestId,
    db: Db,
    actor: Actor,
) -> returns.ReturnPlan:
    await _staff(db, actor, PermissionCode.SUPPORT_DECIDE, store_id)
    await _staff(db, actor, PermissionCode.QUARANTINE_DECIDE, store_id)
    from app.modules.ingestion.evidence import (
        MAX_EVIDENCE_BYTES,
        EvidenceCategory,
        evidence_digest,
        upload,
    )

    data = await file.read(MAX_EVIDENCE_BYTES + 1)
    content_type = file.content_type or ""
    category = EvidenceCategory.PRODUCT
    digest = await to_thread(evidence_digest, category, content_type, data)

    class DisposalFingerprint(service.Body):
        reason: str
        checksum: str
        content_type: str

    async def execute():
        # Verify scope before storing evidence; object identity is deterministic for retries.
        await service.scoped_case(db, case_id, store=store_id)
        evidence = await upload(
            db,
            uuid5(actor.user_id, str(key)),
            store_id,
            actor.user_id,
            category,
            content_type,
            digest,
            data,
        )
        return await returns.request_linked_disposal(
            db, store_id, case_id, scan_id, actor.user_id, key, evidence.id, reason
        )

    return await commit_command(
        db,
        actor.user_id,
        key,
        f"support:return:{case_id}:disposal:{scan_id}",
        DisposalFingerprint(reason=reason, checksum=digest, content_type=content_type),
        returns.ReturnPlan,
        execute,
    )
