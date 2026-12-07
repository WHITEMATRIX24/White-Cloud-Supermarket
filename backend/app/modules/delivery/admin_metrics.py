from uuid import UUID

from sqlalchemy import func, select
from sqlalchemy.ext.asyncio import AsyncSession

from app.modules.delivery.models import DeliveryAttempt, DeliveryTask
from app.modules.delivery.proof_models import DoorPayment
from app.modules.delivery.returns_models import CashSettlement, CashSettlementItem
from app.modules.orders.admin_metrics import scoped_order_ids


async def unsettled_cash(db: AsyncSession, store: UUID) -> int:
    return (
        await db.scalar(
            select(func.count())
            .select_from(DoorPayment)
            .outerjoin(CashSettlementItem, CashSettlementItem.order_id == DoorPayment.order_id)
            .where(
                DoorPayment.order_id.in_(scoped_order_ids(store)),
                DoorPayment.method == "CASH",
                CashSettlementItem.order_id.is_(None),
            )
        )
        or 0
    )


async def delivery_metrics(db: AsyncSession, store: UUID) -> tuple[int, int]:
    tasks = await db.scalar(
        select(func.count())
        .select_from(DeliveryTask)
        .where(
            DeliveryTask.store_id == store,
            DeliveryTask.state.in_(
                ("QUEUED", "ASSIGNED", "ACCEPTED", "OUT_FOR_DELIVERY", "DELIVERY_FAILED")
            ),
        )
    )
    cash = await db.scalar(
        select(func.count())
        .select_from(CashSettlement)
        .where(
            CashSettlement.store_id == store,
            CashSettlement.state == "VARIANCE",
        )
    )
    return tasks or 0, cash or 0


async def delivery_report(db, store, kind, since, until, limit):
    if kind == "cash-settlements":
        cash = CashSettlement
        query = (
            select(
                cash.id,
                cash.state,
                cash.expected_paise,
                cash.received_paise,
                cash.received_paise - cash.expected_paise,
                cash.received_at,
            )
            .where(
                cash.store_id == store,
                cash.received_at >= since,
                cash.received_at < until,
            )
            .order_by(cash.received_at.desc(), cash.id)
        )
        headings = (
            "Settlement",
            "Status",
            "Expected (paise)",
            "Received (paise)",
            "Variance (paise)",
            "Received",
        )
    else:
        attempt = DeliveryAttempt
        query = (
            select(
                DeliveryTask.order_id, attempt.number, attempt.failure_reason, attempt.completed_at
            )
            .join(
                DeliveryTask,
                DeliveryTask.id == attempt.task_id,
            )
            .where(
                DeliveryTask.store_id == store,
                attempt.state == "FAILED",
                attempt.completed_at >= since,
                attempt.completed_at < until,
            )
            .order_by(attempt.completed_at.desc(), attempt.id)
        )
        headings = ("Order", "Attempt", "Failure", "Completed")
    return headings, (await db.execute(query.limit(limit))).all()
