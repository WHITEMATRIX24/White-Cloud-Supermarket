from enum import StrEnum
from uuid import UUID

from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession

from app.modules.catalogue.models import Product, Sku, SkuBarcode


class BarcodeScheme(StrEnum):
    GTIN = "GTIN"
    INTERNAL = "INTERNAL"


def normalize_barcode(scheme: BarcodeScheme, raw_code: str) -> str:
    code = raw_code.strip()
    if scheme == BarcodeScheme.INTERNAL:
        if not 1 <= len(code) <= 64 or not code.isprintable():
            raise ValueError("Invalid internal barcode")
        return code

    if len(code) not in (8, 12, 13, 14) or not code.isascii() or not code.isdecimal():
        raise ValueError("GTIN must contain 8, 12, 13, or 14 ASCII digits")
    weighted_sum = sum(
        int(digit) * (3 if index % 2 == 0 else 1) for index, digit in enumerate(reversed(code[:-1]))
    )
    if int(code[-1]) != (-weighted_sum) % 10:
        raise ValueError("Invalid GTIN check digit")
    return code.zfill(14)


async def find_barcode_candidate(
    session: AsyncSession, scheme: BarcodeScheme, raw_code: str
) -> UUID | None:
    """Resolve an active identifier for intake. Publication has its own eligibility checks."""
    code = normalize_barcode(scheme, raw_code)
    statement = (
        select(SkuBarcode.sku_id)
        .join(Sku, Sku.id == SkuBarcode.sku_id)
        .join(Product, Product.id == Sku.product_id)
        .where(
            SkuBarcode.scheme == scheme,
            SkuBarcode.normalized_code == code,
            SkuBarcode.retired_at.is_(None),
            Sku.is_active,
            Product.is_active,
        )
    )
    mapped = await session.scalar(statement)
    if mapped is None and scheme == BarcodeScheme.INTERNAL:
        return await session.scalar(
            select(Sku.id)
            .join(Product, Product.id == Sku.product_id)
            .where(Sku.sku_code == code, Sku.is_active, Product.is_active)
        )
    return mapped
