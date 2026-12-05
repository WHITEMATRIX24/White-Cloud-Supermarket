from uuid import UUID

from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession

from app.modules.catalogue.models import Sku


async def lock_sku(db: AsyncSession, sku_id: UUID) -> None:
    await db.execute(select(Sku.id).where(Sku.id == sku_id).with_for_update())
