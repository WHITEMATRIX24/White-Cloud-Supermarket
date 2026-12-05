from dataclasses import dataclass
from uuid import UUID

from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession

from app.modules.platform.models import (
    LegalEntity,
    ServiceArea,
    ServiceAreaPostalCode,
    Store,
    StoreServiceArea,
)

POSTAL_CODE_PATTERN = r"^[1-9][0-9]{5}$"


@dataclass(frozen=True)
class ServingArea:
    store_id: UUID
    service_area_id: UUID
    timezone: str


def _coverage(postal_code: str):
    return (
        select(Store.id, ServiceArea.id, Store.timezone)
        .select_from(ServiceAreaPostalCode)
        .join(ServiceArea, ServiceArea.id == ServiceAreaPostalCode.service_area_id)
        .join(StoreServiceArea, StoreServiceArea.service_area_id == ServiceArea.id)
        .join(Store, Store.id == StoreServiceArea.store_id)
        .join(LegalEntity, LegalEntity.id == Store.legal_entity_id)
        .where(
            ServiceAreaPostalCode.postal_code == postal_code,
            ServiceArea.is_active,
            StoreServiceArea.is_active,
            Store.is_active,
            LegalEntity.is_active,
        )
        .order_by(StoreServiceArea.priority, Store.code, ServiceArea.code)
    )


async def resolve_service_area(session: AsyncSession, postal_code: str) -> ServingArea | None:
    match = (await session.execute(_coverage(postal_code).limit(1))).one_or_none()
    return ServingArea(*match) if match else None


async def serving_areas(session: AsyncSession, postal_code: str) -> list[ServingArea]:
    return [ServingArea(*row) for row in (await session.execute(_coverage(postal_code))).all()]


async def has_active_area(session: AsyncSession, postal_code: str) -> bool:
    return (
        await session.scalar(
            select(ServiceArea.id)
            .join(ServiceAreaPostalCode)
            .where(ServiceArea.is_active, ServiceAreaPostalCode.postal_code == postal_code)
            .limit(1)
        )
        is not None
    )


async def has_active_mapping(session: AsyncSession, store_id: UUID, area_id: UUID) -> bool:
    return (
        await session.scalar(
            select(StoreServiceArea.store_id)
            .join(ServiceArea)
            .where(
                StoreServiceArea.store_id == store_id,
                StoreServiceArea.service_area_id == area_id,
                StoreServiceArea.is_active,
                ServiceArea.is_active,
            )
        )
        is not None
    )
