from uuid import UUID

from pydantic import BaseModel
from sqlalchemy import or_, select
from sqlalchemy.ext.asyncio import AsyncSession

from app.core.decision_history import current_decisions
from app.modules.catalogue.models import Category, Product, ProductVersion, Sku, Supplier
from app.modules.catalogue.publication_models import ProductDataDecision
from app.modules.taxation.models import TaxClassification


class ReceivingChoice(BaseModel):
    id: UUID
    label: str
    detail: str


def product_review_outcome(version_id, store_id: UUID):
    return (
        current_decisions(ProductDataDecision)
        .with_only_columns(ProductDataDecision.outcome)
        .where(
            ProductDataDecision.store_id == store_id,
            ProductDataDecision.product_version_id == version_id,
        )
        .scalar_subquery()
    )


async def receiving_suppliers(db: AsyncSession, search: str, limit: int) -> list[ReceivingChoice]:
    query = select(Supplier.id, Supplier.name, Supplier.code).where(Supplier.is_active)
    if search:
        query = query.where(
            or_(
                Supplier.name.icontains(search, autoescape=True),
                Supplier.code.icontains(search, autoescape=True),
            )
        )
    return [
        ReceivingChoice(id=supplier, label=name, detail=code)
        for supplier, name, code in await db.execute(
            query.order_by(Supplier.name, Supplier.id).limit(limit)
        )
    ]


async def receiving_versions(
    db: AsyncSession, store_id: UUID, search: str, limit: int
) -> list[ReceivingChoice]:
    query = (
        select(
            ProductVersion.id,
            ProductVersion.name,
            Sku.sku_code,
            ProductVersion.version,
            product_review_outcome(ProductVersion.id, store_id),
        )
        .join(Sku, Sku.id == ProductVersion.sku_id)
        .join(Product, Product.id == Sku.product_id)
        .where(Sku.is_active, Product.is_active)
    )
    if search:
        query = query.where(
            or_(
                ProductVersion.name.icontains(search, autoescape=True),
                Sku.sku_code.icontains(search, autoescape=True),
            )
        )
    return [
        ReceivingChoice(
            id=version,
            label=name,
            detail=f"{sku} · v{number}" + (f" · {outcome}" if outcome else ""),
        )
        for version, name, sku, number, outcome in await db.execute(
            query.order_by(ProductVersion.name, Sku.sku_code, ProductVersion.version.desc()).limit(
                limit
            )
        )
    ]


async def receiving_classifications(
    db: AsyncSession, *, tax: bool, search: str, limit: int
) -> list[ReceivingChoice]:
    if tax:
        code, name = TaxClassification.code, TaxClassification.description
        query = select(TaxClassification.id, name, code)
    else:
        code, name = Category.code, Category.name
        query = select(Category.id, name, code).where(Category.is_active)
    if search:
        query = query.where(
            or_(name.icontains(search, autoescape=True), code.icontains(search, autoescape=True))
        )
    return [
        ReceivingChoice(id=key, label=label, detail=detail)
        for key, label, detail in await db.execute(query.order_by(name, code).limit(limit))
    ]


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
