from uuid import UUID

from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession

from app.modules.catalogue.models import Product, ProductVersion, Sku, Supplier


async def get_receiving_versions(
    session: AsyncSession, version_ids: set[UUID]
) -> dict[UUID, tuple[UUID, UUID]]:
    rows = await session.execute(
        select(ProductVersion.id, ProductVersion.sku_id, ProductVersion.label_version_id)
        .join(Sku, Sku.id == ProductVersion.sku_id)
        .join(Product, Product.id == Sku.product_id)
        .where(ProductVersion.id.in_(version_ids), Sku.is_active, Product.is_active)
    )
    return {version_id: (sku_id, label_id) for version_id, sku_id, label_id in rows}


async def is_active_supplier(session: AsyncSession, supplier_id: UUID) -> bool:
    return bool(await session.scalar(select(Supplier.is_active).where(Supplier.id == supplier_id)))


async def supplier_exists(session: AsyncSession, supplier_id: UUID) -> bool:
    return await session.get(Supplier, supplier_id) is not None
