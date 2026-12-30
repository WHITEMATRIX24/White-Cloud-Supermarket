from uuid import UUID

from sqlalchemy import func, select, union
from sqlalchemy.ext.asyncio import AsyncSession

from app.modules.catalogue.models import VIRTUAL_TYPES, ProductVersion, Sku
from app.modules.catalogue.publication_models import ProductVersionOrigin
from app.modules.catalogue.receiving import product_review_outcome
from app.modules.ingestion.review import (
    submitted_versions,
    superseded_correction_versions,
    withdrawn_only_versions,
)
from app.modules.inventory.eligibility import received_versions


async def pending_review_count(db: AsyncSession, store_id: UUID) -> int:
    versions = union(
        select(ProductVersionOrigin.product_version_id).where(
            ProductVersionOrigin.store_id == store_id,
            ProductVersionOrigin.product_version_id.not_in(withdrawn_only_versions(store_id)),
        ),
        received_versions(store_id),
        submitted_versions(store_id),
    ).subquery()
    decision = product_review_outcome(versions.c.product_version_id, store_id)
    return (
        await db.scalar(
            select(func.count())
            .select_from(versions)
            .join(ProductVersion, ProductVersion.id == versions.c.product_version_id)
            .join(Sku, Sku.id == ProductVersion.sku_id)
            .where(
                Sku.is_active,
                ~(
                    Sku.product_type.in_(VIRTUAL_TYPES)
                    & Sku.sku_code.startswith("COMBO-")
                    & (Sku.combo_revision > 0)
                ),
                ProductVersion.id.not_in(superseded_correction_versions(store_id)),
            )
            .where(decision.is_(None) | (decision == "CORRECTION_REQUESTED"))
        )
        or 0
    )
