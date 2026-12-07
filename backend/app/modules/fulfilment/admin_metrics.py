from uuid import UUID

from sqlalchemy import func, select
from sqlalchemy.ext.asyncio import AsyncSession

from app.modules.fulfilment.models import PickTask


async def active_pick_count(db: AsyncSession, store: UUID) -> int:
    return (
        await db.scalar(
            select(func.count())
            .select_from(PickTask)
            .where(
                PickTask.store_id == store,
                PickTask.state.in_(("QUEUED", "ASSIGNED", "PICKING")),
            )
        )
        or 0
    )
