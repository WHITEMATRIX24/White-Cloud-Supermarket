from dataclasses import dataclass
from uuid import UUID

from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession

from app.core.problems import CommandProblem
from app.modules.platform.models import LegalEntity, Store


@dataclass(frozen=True)
class StoreContext:
    id: UUID
    code: str
    name: str
    timezone: str
    is_active: bool


async def assigned_store_context(
    session: AsyncSession, store_ids: set[UUID]
) -> dict[UUID, StoreContext]:
    if not store_ids:
        return {}
    rows = await session.execute(
        select(
            Store.id, Store.code, Store.name, Store.timezone, Store.is_active, LegalEntity.is_active
        )
        .join(LegalEntity)
        .where(Store.id.in_(store_ids))
    )
    return {
        store_id: StoreContext(store_id, code, name, timezone, store_active and entity_active)
        for store_id, code, name, timezone, store_active, entity_active in rows
    }


async def is_active_store(session: AsyncSession, store_id: UUID) -> bool:
    return await active_store_timezone(session, store_id) is not None


async def active_store_ids(session: AsyncSession) -> list[UUID]:
    return list(
        await session.scalars(
            select(Store.id)
            .join(LegalEntity)
            .where(Store.is_active, LegalEntity.is_active)
            .order_by(Store.id)
        )
    )


async def active_store_timezone(session: AsyncSession, store_id: UUID) -> str | None:
    statement = (
        select(Store.timezone)
        .join(LegalEntity, Store.legal_entity_id == LegalEntity.id)
        .where(Store.id == store_id, Store.is_active, LegalEntity.is_active)
    )
    return await session.scalar(statement)


async def lock_operating_store(session: AsyncSession, store_id: UUID) -> Store:
    # Serialize configuration and commerce while allowing foreign-key checks from inventory writes.
    store = await session.get(
        Store, store_id, with_for_update={"key_share": True}, populate_existing=True
    )
    if store is None:
        raise CommandProblem(404, "STORE_NOT_FOUND")
    return store


async def store_timezone(session: AsyncSession, store_id: UUID) -> str:
    timezone = await session.scalar(select(Store.timezone).where(Store.id == store_id))
    if timezone is None:
        raise CommandProblem(404, "STORE_NOT_FOUND")
    return timezone
