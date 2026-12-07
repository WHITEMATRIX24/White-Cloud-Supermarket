from uuid import UUID

from sqlalchemy import func, select
from sqlalchemy.ext.asyncio import AsyncSession

from app.modules.delivery.models import DeliveryTask
from app.modules.delivery.returns_models import CashSettlement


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
