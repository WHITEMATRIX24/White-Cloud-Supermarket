from uuid import UUID

from sqlalchemy.ext.asyncio import AsyncSession

from app.modules.taxation.models import TaxClassification


async def classification_exists(db: AsyncSession, classification_id: UUID) -> bool:
    return await db.get(TaxClassification, classification_id) is not None
