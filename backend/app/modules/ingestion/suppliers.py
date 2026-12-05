from enum import StrEnum
from uuid import UUID

from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession

from app.modules.catalogue.barcodes import BarcodeScheme, find_barcode_candidate
from app.modules.catalogue.receiving import is_active_supplier
from app.modules.ingestion.models import SupplierCatalogueEntry


async def supplier_entries(
    db: AsyncSession,
    store_id: UUID,
    supplier_id: UUID,
    scheme: str,
    barcode: str,
) -> list[SupplierCatalogueEntry]:
    return list(
        await db.scalars(
            select(SupplierCatalogueEntry)
            .where(
                SupplierCatalogueEntry.store_id == store_id,
                SupplierCatalogueEntry.supplier_id == supplier_id,
                SupplierCatalogueEntry.scheme == scheme,
                SupplierCatalogueEntry.normalized_barcode == barcode,
                SupplierCatalogueEntry.authorized,
            )
            .order_by(SupplierCatalogueEntry.updated_at.desc(), SupplierCatalogueEntry.id)
            .limit(12)
        )
    )


async def reference_entries(db: AsyncSession, store_id: UUID, purchase_ref: str):
    return (
        await db.scalars(
            select(SupplierCatalogueEntry).where(
                SupplierCatalogueEntry.store_id == store_id,
                SupplierCatalogueEntry.purchase_ref == purchase_ref,
                SupplierCatalogueEntry.authorized,
            )
        )
    ).all()


async def supplier_issues(
    db: AsyncSession,
    store_id: UUID,
    supplier_id: UUID | None,
    purchase_ref: str | None,
    scheme: str,
    barcode: str,
) -> list[str]:
    if supplier_id is None:
        return ["SUPPLIER_MISSING"]
    if not await is_active_supplier(db, supplier_id):
        return ["SUPPLIER_UNAVAILABLE"]
    if purchase_ref is None:
        return ["PURCHASE_REFERENCE_MISSING"]
    entries = await reference_entries(db, store_id, purchase_ref)
    if not entries:
        return ["PURCHASE_REFERENCE_REVIEW_REQUIRED"]
    if not any(
        item.supplier_id == supplier_id
        and item.scheme == scheme
        and item.normalized_barcode == barcode
        for item in entries
    ):
        return ["PURCHASE_REFERENCE_MISMATCH"]
    return []


class ReceiptReferenceStatus(StrEnum):
    MISSING = "MISSING"
    UNVERIFIED = "UNVERIFIED"
    MATCHED = "MATCHED"
    MISMATCH = "MISMATCH"


async def receipt_reference_status(
    db: AsyncSession,
    store_id: UUID,
    supplier_id: UUID,
    purchase_ref: str | None,
    sku_ids: set[UUID],
) -> ReceiptReferenceStatus:
    if not purchase_ref:
        return ReceiptReferenceStatus.MISSING
    entries = await reference_entries(db, store_id, purchase_ref)
    if not entries:
        return ReceiptReferenceStatus.UNVERIFIED
    authorized_skus = {
        await find_barcode_candidate(db, BarcodeScheme(item.scheme), item.normalized_barcode)
        for item in entries
        if item.supplier_id == supplier_id
    }
    return (
        ReceiptReferenceStatus.MATCHED
        if sku_ids.issubset(authorized_skus)
        else ReceiptReferenceStatus.MISMATCH
    )
