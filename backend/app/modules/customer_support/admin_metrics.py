from uuid import UUID

from sqlalchemy import func, select
from sqlalchemy.ext.asyncio import AsyncSession

from app.modules.customer_support.models import SupportCase


async def open_support_count(db: AsyncSession, store: UUID) -> int:
    return (
        await db.scalar(
            select(func.count())
            .select_from(SupportCase)
            .where(
                SupportCase.store_id == store,
                SupportCase.state.not_in(("RESOLVED", "CLOSED")),
            )
        )
        or 0
    )
