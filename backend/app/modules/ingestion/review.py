from uuid import UUID

from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession

from app.modules.ingestion.models import Draft


def submitted_versions(store_id: UUID):
    return (
        select(Draft.submitted_version_id.label("product_version_id"))
        .where(
            Draft.store_id == store_id,
            Draft.state == "SUBMITTED",
            Draft.submitted_version_id.is_not(None),
        )
        .distinct()
    )


async def submitted_version_ids(
    db: AsyncSession, store_id: UUID, after: UUID | None, limit: int
) -> list[UUID]:
    query = submitted_versions(store_id)
    if after is not None:
        query = query.where(Draft.submitted_version_id > after)
    return list(await db.scalars(query.order_by(Draft.submitted_version_id).limit(limit)))


async def has_submitted_version(db: AsyncSession, store_id: UUID, version_id: UUID) -> bool:
    return (
        await db.scalar(
            select(Draft.id)
            .where(
                Draft.store_id == store_id,
                Draft.submitted_version_id == version_id,
                Draft.state == "SUBMITTED",
            )
            .limit(1)
        )
        is not None
    )
