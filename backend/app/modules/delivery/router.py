from datetime import datetime
from typing import Annotated
from uuid import UUID

from fastapi import APIRouter, Depends, Path
from pydantic import BaseModel, ConfigDict
from redis.exceptions import RedisError
from sqlalchemy import func, select

from app.core.config import settings
from app.core.idempotency import commit_command
from app.core.problems import CommandProblem
from app.modules.assisted_orders.models import DoorCollection
from app.modules.catalogue.router import WRITE_ERRORS, Actor, Db, RequestId, WorkflowRoute
from app.modules.delivery import cash_settlement, dispatch, proof, returns, upi
from app.modules.delivery.admin_reads import DeliveryHistory, delivery_history
from app.modules.delivery.models import DeliveryAttempt, DeliveryTask, DispatchBagScan
from app.modules.delivery.proof_models import DoorPayment
from app.modules.delivery.returns_models import CashSettlement, ReturnReceipt
from app.modules.fulfilment.models import OrderBag, PickTask
from app.modules.fulfilment.packing import BagLabel
from app.modules.identity.address_router import private_address_response
from app.modules.identity.authorization import PermissionCode, has_permission, is_super_admin
from app.modules.identity.customer_otp import OtpDeliveryError, OtpSender
from app.modules.identity.login_limits import allow_attempts, login_redis
from app.modules.orders.adjustments import adjusted_payable
from app.modules.orders.carts import Body, EditRevision
from app.modules.orders.checkout import OrderRef
from app.modules.orders.models import OrderException
from app.modules.orders.packs import order_packs
from app.modules.orders.router import Limit, _staff
from app.modules.payments.providers import DynamicUpiProvider

router = APIRouter(
    prefix="/delivery/stores/{store_id}/tasks",
    tags=["delivery"],
    route_class=WorkflowRoute,
    responses=WRITE_ERRORS,
    dependencies=[Depends(private_address_response)],
)
manager_router = APIRouter(
    prefix="/manager/stores/{store_id}/cash-settlements",
    tags=["cash settlements"],
    route_class=WorkflowRoute,
    responses=WRITE_ERRORS,
)


@router.get("")
async def queue(
    store_id: UUID, db: Db, actor: Actor, limit: Limit = 25, order_id: UUID | None = None
) -> list[dispatch.DeliveryTaskView]:
    manager = await has_permission(db, actor, PermissionCode.DELIVERY_MONITOR, store_id=store_id)
    query = select(DeliveryTask).where(DeliveryTask.store_id == store_id)
    if not manager:
        if not await has_permission(
            db,
            actor,
            PermissionCode.DELIVERY_COMPLETE,
            store_id=store_id,
            resource_user_id=actor.user_id,
        ):
            raise CommandProblem(403, "DELIVERY_RIDER_SCOPE_DENIED")
        query = query.where(DeliveryTask.rider_id == actor.user_id)
    if order_id:
        query = query.where(DeliveryTask.order_id == order_id)
    active_first = DeliveryTask.state.in_(
        ("ASSIGNED", "ACCEPTED", "OUT_FOR_DELIVERY", "DELIVERY_FAILED")
    )
    rows = await db.scalars(
        query.order_by(active_first.desc(), DeliveryTask.created_at.desc(), DeliveryTask.id).limit(
            limit
        )
    )
    return [dispatch.DeliveryTaskView.model_validate(task) for task in rows]


class RiderSettlement(BaseModel):
    model_config = ConfigDict(from_attributes=True)
    id: UUID
    expected_paise: int
    received_paise: int
    variance_paise: int
    state: str
    received_at: datetime


@router.get("/cash-settlements/me")
async def rider_settlements(
    store_id: UUID, db: Db, actor: Actor, limit: Limit = 25
) -> list[RiderSettlement]:
    if not await has_permission(
        db,
        actor,
        PermissionCode.DELIVERY_COLLECT,
        store_id=store_id,
        resource_user_id=actor.user_id,
    ):
        raise CommandProblem(403, "DELIVERY_RIDER_SCOPE_DENIED")
    rows = await db.scalars(
        select(CashSettlement)
        .where(CashSettlement.store_id == store_id, CashSettlement.rider_id == actor.user_id)
        .order_by(CashSettlement.received_at.desc(), CashSettlement.id)
        .limit(limit)
    )
    return [RiderSettlement.model_validate(row) for row in rows]


@router.get("/{task_id}")
async def work(store_id: UUID, task_id: UUID, db: Db, actor: Actor) -> dispatch.DispatchWork:
    task, order = await dispatch.locked_delivery(db, store_id, task_id)
    manager = await has_permission(db, actor, PermissionCode.DELIVERY_MONITOR, store_id=store_id)
    if not manager:
        await dispatch.require_rider(db, task, actor)
    assigned_rider = task.rider_id == actor.user_id and await has_permission(
        db,
        actor,
        PermissionCode.DELIVERY_COMPLETE,
        store_id=store_id,
        resource_user_id=task.rider_id,
    )
    attempt = await dispatch.active_attempt(db, task)
    attempt_query = select(DeliveryAttempt).where(DeliveryAttempt.task_id == task.id)
    if not manager:
        attempt_query = attempt_query.where(DeliveryAttempt.rider_id == actor.user_id)
    last = await db.scalar(attempt_query.order_by(DeliveryAttempt.number.desc()).limit(1))
    expected = "SEALED" if order.status == "PACKED" else "DISPATCHED"
    count = await db.scalar(
        select(func.count(OrderBag.id))
        .join(PickTask, PickTask.id == OrderBag.task_id)
        .where(PickTask.order_id == order.id, OrderBag.state == expected)
    )
    scanned = 0
    if attempt:
        scanned = await db.scalar(
            select(func.count(DispatchBagScan.bag_id))
            .join(OrderBag, OrderBag.id == DispatchBagScan.bag_id)
            .where(DispatchBagScan.attempt_id == attempt.id, OrderBag.state == expected)
        )
    collection = await db.get(DoorCollection, order.id)
    payment = await db.get(DoorPayment, order.id)
    returned = await db.scalar(
        select(func.count(ReturnReceipt.id)).where(ReturnReceipt.task_id == task.id)
    )
    exceptions = []
    if last and order.status in {"OUT_FOR_DELIVERY", "DELIVERY_FAILED", "RETURN_RECEIVED"}:
        exceptions = list(
            await db.scalars(
                select(OrderException.code)
                .where(
                    OrderException.order_id == order.id,
                    OrderException.resource_id == last.id,
                    OrderException.code.in_(
                        ("PAYMENT_COLLECTED_PROOF_FAILED", "PAID_DELIVERY_FAILED")
                    ),
                )
                .order_by(OrderException.code)
            )
        )
    if order.safety_blocked:
        exceptions.append("DELIVERY_SAFETY_HOLD")
    return dispatch.DispatchWork(
        packs=await order_packs(db, order),
        **dispatch.DeliveryTaskView.model_validate(task).model_dump(),
        order_revision=order.revision,
        attempt=dispatch.AttemptView.model_validate(attempt) if attempt else None,
        outstanding_bags=count - scanned,
        address=(
            dispatch.RiderAddress.model_validate(order.address_snapshot)
            if attempt and assigned_rider
            else None
        ),
        order_status=order.status,
        last_attempt=dispatch.AttemptView.model_validate(last) if last else None,
        collection_state=collection.state if collection else None,
        collected_payment=(
            dispatch.CollectedPayment.model_validate(payment)
            if payment and (manager or payment.rider_id == actor.user_id)
            else None
        ),
        exceptions=exceptions,
        bags_returned=returned,
        reattempt_available=(
            manager
            and task.state == "DELIVERY_FAILED"
            and order.status == "DELIVERY_FAILED"
            and not order.safety_blocked
            and not returned
            and last is not None
            and last.number < settings.delivery_max_attempts
        ),
        collection_due_paise=(
            await adjusted_payable(db, order)
            if collection and collection.state in {"COLLECTION_DUE", "COLLECTION_FAILED"}
            else None
        ),
    )


@router.get("/{task_id}/history")
async def task_history(store_id: UUID, task_id: UUID, db: Db, actor: Actor) -> DeliveryHistory:
    await _staff(db, actor, PermissionCode.DELIVERY_MONITOR, store_id)
    return await delivery_history(db, store_id, task_id)


@router.post("/{task_id}/assignment")
async def assign(
    store_id: UUID, task_id: UUID, body: dispatch.RiderInput, key: RequestId, db: Db, actor: Actor
) -> dispatch.DeliveryTaskView:
    await _staff(db, actor, PermissionCode.DELIVERY_MONITOR, store_id)
    return await commit_command(
        db,
        actor.user_id,
        key,
        f"delivery:{task_id}:assign",
        body,
        dispatch.DeliveryTaskView,
        lambda: dispatch.assign_rider(db, store_id, task_id, actor.user_id, key, body),
    )


@router.post("/{task_id}/accept")
async def accept(
    store_id: UUID, task_id: UUID, key: RequestId, db: Db, actor: Actor
) -> dispatch.AttemptView:
    return await commit_command(
        db,
        actor.user_id,
        key,
        f"delivery:{task_id}:accept",
        Body(),
        dispatch.AttemptView,
        lambda: dispatch.accept_task(db, store_id, task_id, actor, key),
    )


@router.post("/{task_id}/bag-scans")
async def scan_bag(
    store_id: UUID, task_id: UUID, body: BagLabel, key: RequestId, db: Db, actor: Actor
) -> dispatch.BagScanView:
    return await commit_command(
        db,
        actor.user_id,
        key,
        f"delivery:{task_id}:bag-scan",
        body,
        dispatch.BagScanView,
        lambda: dispatch.scan_dispatch_bag(db, store_id, task_id, actor, key, body.label_code),
    )


@router.post("/{task_id}/dispatch")
async def send(
    store_id: UUID, task_id: UUID, body: EditRevision, key: RequestId, db: Db, actor: Actor
) -> OrderRef:
    return await commit_command(
        db,
        actor.user_id,
        key,
        f"delivery:{task_id}:dispatch",
        body,
        OrderRef,
        lambda: dispatch.dispatch(db, store_id, task_id, actor, key, body),
    )


@router.post("/{task_id}/cash-collection", status_code=201)
async def cash(
    store_id: UUID, task_id: UUID, body: proof.CashInput, key: RequestId, db: Db, actor: Actor
) -> proof.CollectionView:
    return await commit_command(
        db,
        actor.user_id,
        key,
        f"delivery:{task_id}:cash",
        body,
        proof.CollectionView,
        lambda: proof.collect_cash(db, store_id, task_id, actor, key, body),
    )


Upi = Annotated[DynamicUpiProvider | None, Depends(upi.get_dynamic_upi_provider)]


@router.post("/{task_id}/upi", status_code=201)
async def start_upi(
    store_id: UUID, task_id: UUID, db: Db, actor: Actor, provider: Upi
) -> upi.UpiView:
    if provider is None:
        raise CommandProblem(503, "DELIVERY_UPI_UNAVAILABLE")
    return await upi.start_upi(db, store_id, task_id, actor, provider)


@router.post("/{task_id}/upi/{session_id}/verify")
async def verify_upi(
    store_id: UUID,
    task_id: UUID,
    session_id: UUID,
    key: RequestId,
    db: Db,
    actor: Actor,
    provider: Upi,
) -> proof.CollectionView:
    if provider is None:
        raise CommandProblem(503, "DELIVERY_UPI_UNAVAILABLE")
    return await upi.verify_upi(db, store_id, task_id, actor, key, session_id, provider)


async def _limit_otp(task_id: UUID, rider_id: UUID, purpose: str, limit: int) -> None:
    try:
        allowed = await allow_attempts(
            login_redis,
            f"delivery-otp-{purpose}",
            (("task-rider", f"{task_id}:{rider_id}", limit), ("rider", str(rider_id), 60)),
            600,
        )
    except RedisError:
        raise CommandProblem(503, "DELIVERY_OTP_UNAVAILABLE") from None
    if not allowed:
        raise CommandProblem(429, "DELIVERY_OTP_RATE_LIMIT")


@router.post("/{task_id}/otp", status_code=202)
async def issue_otp(
    store_id: UUID,
    task_id: UUID,
    key: RequestId,
    db: Db,
    actor: Actor,
    sender: Annotated[OtpSender | None, Depends(proof.get_delivery_otp_sender)],
) -> proof.OtpView:
    secret = proof.otp_secret()
    if sender is None:
        raise CommandProblem(503, "DELIVERY_OTP_UNAVAILABLE")
    await _limit_otp(task_id, actor.user_id, "issue", 3)
    challenge, code, phone = await proof.prepare_otp(db, store_id, task_id, actor, key, secret)
    await db.commit()
    try:
        await sender.send_code(phone_e164=phone, code=code, message_id=challenge.challenge_id)
    except OtpDeliveryError:
        raise CommandProblem(503, "DELIVERY_OTP_UNAVAILABLE") from None
    await proof.mark_otp_sent(db, challenge.challenge_id)
    await db.commit()
    return challenge


@router.post("/{task_id}/delivery-proof")
async def confirm_delivery(
    store_id: UUID, task_id: UUID, body: proof.VerifyOtp, key: RequestId, db: Db, actor: Actor
) -> OrderRef:
    await _limit_otp(task_id, actor.user_id, "verify", 20)
    result = await proof.finish_delivery(
        db, store_id, task_id, actor, key, body, proof.otp_secret()
    )
    await db.commit()
    if result is None:
        raise CommandProblem(409, "DELIVERY_OTP_INVALID_OR_EXPIRED")
    return result


@router.post("/{task_id}/failure")
async def fail(
    store_id: UUID, task_id: UUID, body: proof.Failure, key: RequestId, db: Db, actor: Actor
) -> OrderRef:
    return await commit_command(
        db,
        actor.user_id,
        key,
        f"delivery:{task_id}:failure",
        body,
        OrderRef,
        lambda: proof.fail_delivery(db, store_id, task_id, actor, key, body),
    )


@router.post("/{task_id}/reattempt")
async def reattempt(
    store_id: UUID, task_id: UUID, body: proof.Reattempt, key: RequestId, db: Db, actor: Actor
) -> OrderRef:
    await _staff(db, actor, PermissionCode.DELIVERY_MONITOR, store_id)
    return await commit_command(
        db,
        actor.user_id,
        key,
        f"delivery:{task_id}:reattempt",
        body,
        OrderRef,
        lambda: proof.authorize_reattempt(db, store_id, task_id, actor.user_id, key, body),
    )


async def _require_return_handoff(db: Db, actor: Actor, store_id: UUID) -> None:
    if await has_permission(db, actor, PermissionCode.RECEIPT_SUBMIT, store_id=store_id):
        return
    await _staff(db, actor, PermissionCode.DELIVERY_MONITOR, store_id)


@router.get("/return-bags/{label}")
async def return_bag_work(
    store_id: UUID,
    label: Annotated[str, Path(pattern=r"^[A-Z0-9-]{6,48}$")],
    db: Db,
    actor: Actor,
) -> returns.ReturnBagWork:
    await _require_return_handoff(db, actor, store_id)
    return await returns.return_bag_work(db, store_id, label)


@router.post("/{task_id}/returns", status_code=201)
async def return_bag(
    store_id: UUID, task_id: UUID, body: returns.ReturnInput, key: RequestId, db: Db, actor: Actor
) -> returns.ReceiptView:
    await _require_return_handoff(db, actor, store_id)
    return await commit_command(
        db,
        actor.user_id,
        key,
        f"delivery:{task_id}:return",
        body,
        returns.ReceiptView,
        lambda: returns.receive_bag(db, store_id, task_id, actor.user_id, key, body),
    )


@router.get("/{task_id}/returns")
async def return_review(
    store_id: UUID, task_id: UUID, db: Db, actor: Actor
) -> list[returns.ReturnReviewLine]:
    await _staff(db, actor, PermissionCode.DELIVERY_MONITOR, store_id)
    return await returns.return_review(db, store_id, task_id)


@router.post("/{task_id}/returns/{receipt_id}/items/{scan_id}/disposition")
async def return_disposition(
    store_id: UUID,
    task_id: UUID,
    receipt_id: UUID,
    scan_id: UUID,
    body: returns.DispositionInput,
    key: RequestId,
    db: Db,
    actor: Actor,
) -> returns.DispositionView:
    await _staff(db, actor, PermissionCode.DELIVERY_MONITOR, store_id)
    return await commit_command(
        db,
        actor.user_id,
        key,
        f"delivery:return:{receipt_id}:{scan_id}",
        body,
        returns.DispositionView,
        lambda: returns.disposition(
            db, store_id, task_id, receipt_id, scan_id, actor.user_id, key, body
        ),
    )


@router.post("/{task_id}/returns/close")
async def close_returns(
    store_id: UUID,
    task_id: UUID,
    body: returns.FinalReturnReview,
    key: RequestId,
    db: Db,
    actor: Actor,
) -> OrderRef:
    await _staff(db, actor, PermissionCode.DELIVERY_MONITOR, store_id)
    return await commit_command(
        db,
        actor.user_id,
        key,
        f"delivery:{task_id}:return:close",
        body,
        OrderRef,
        lambda: returns.close_return(db, store_id, task_id, actor.user_id, key, body),
    )


@manager_router.get("")
async def settlements(
    store_id: UUID, db: Db, actor: Actor, limit: Limit = 25
) -> list[cash_settlement.SettlementView]:
    await _staff(db, actor, PermissionCode.DELIVERY_MONITOR, store_id)
    rows = await db.scalars(
        select(CashSettlement)
        .where(CashSettlement.store_id == store_id)
        .order_by(CashSettlement.received_at.desc(), CashSettlement.id)
        .limit(limit)
    )
    return [cash_settlement.SettlementView.model_validate(row) for row in rows]


@manager_router.post("", status_code=201)
async def settle_cash(
    store_id: UUID, body: cash_settlement.CashReceipt, key: RequestId, db: Db, actor: Actor
) -> cash_settlement.SettlementView:
    await _staff(db, actor, PermissionCode.DELIVERY_MONITOR, store_id)
    return await commit_command(
        db,
        actor.user_id,
        key,
        f"cash:{store_id}:receipt",
        body,
        cash_settlement.SettlementView,
        lambda: cash_settlement.receive_cash(db, store_id, actor.user_id, key, body),
    )


@manager_router.get("/unsettled")
async def unsettled_cash_collections(
    store_id: UUID, db: Db, actor: Actor, after: UUID | None = None, limit: Limit = 25
) -> list[cash_settlement.CashCollectionView]:
    await _staff(db, actor, PermissionCode.DELIVERY_MONITOR, store_id)
    return await cash_settlement.unsettled_collections(db, store_id, after, limit)


@manager_router.get("/{settlement_id}")
async def settlement_detail(
    store_id: UUID, settlement_id: UUID, db: Db, actor: Actor
) -> cash_settlement.SettlementDetail:
    await _staff(db, actor, PermissionCode.DELIVERY_MONITOR, store_id)
    return await cash_settlement.settlement_detail(db, store_id, settlement_id)


@manager_router.post("/{settlement_id}/variance-review")
async def review_variance(
    store_id: UUID,
    settlement_id: UUID,
    body: cash_settlement.CashVarianceReview,
    key: RequestId,
    db: Db,
    actor: Actor,
) -> cash_settlement.SettlementView:
    await _staff(db, actor, PermissionCode.DELIVERY_MONITOR, store_id)
    super_admin = await is_super_admin(db, actor)
    return await commit_command(
        db,
        actor.user_id,
        key,
        f"cash:{settlement_id}:review",
        body,
        cash_settlement.SettlementView,
        lambda: cash_settlement.resolve_variance(
            db, store_id, settlement_id, actor.user_id, key, body, super_admin=super_admin
        ),
    )
