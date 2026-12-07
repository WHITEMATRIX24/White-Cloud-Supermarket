from datetime import date, timedelta
from uuid import UUID

from sqlalchemy import func, select
from sqlalchemy.ext.asyncio import AsyncSession

from app.modules.inventory.integrity_models import InventoryException
from app.modules.inventory.models import Lot


async def inventory_metrics(db: AsyncSession, store: UUID, today: date) -> tuple[int, int]:
    exceptions = await db.scalar(
        select(func.count())
        .select_from(InventoryException)
        .where(
            InventoryException.store_id == store,
            InventoryException.resolved_at.is_(None),
        )
    )
    expiry = await db.scalar(
        select(func.count())
        .select_from(Lot)
        .where(
            Lot.store_id == store,
            Lot.physical_on_hand > 0,
            Lot.expires_on >= today,
            Lot.expires_on <= today + timedelta(days=7),
        )
    )
    return exceptions or 0, expiry or 0
