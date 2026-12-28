from datetime import UTC, datetime

import pytest
from sqlalchemy import text
from sqlalchemy.exc import DBAPIError, IntegrityError
from sqlalchemy.ext.asyncio import AsyncConnection, AsyncSession

from app.modules.catalogue.barcodes import BarcodeScheme, find_barcode_candidate, normalize_barcode
from app.modules.catalogue.models import (
    Product,
    ProductLabelVersion,
    ProductVersion,
    Sku,
    SkuBarcode,
)
from app.modules.identity.models import User


@pytest.mark.parametrize("code", ["036000291452", "0036000291452", "00036000291452"])
def test_gtin_forms_normalize_to_one_identifier(code: str) -> None:
    assert normalize_barcode(BarcodeScheme.GTIN, code) == "00036000291452"


@pytest.mark.parametrize("code", ["036000291453", "００３６０００２９１４５２", "36000291452"])
def test_invalid_gtin_is_rejected(code: str) -> None:
    with pytest.raises(ValueError, match="GTIN"):
        normalize_barcode(BarcodeScheme.GTIN, code)


async def test_catalogue_preserves_barcode_and_label_identity(
    database_connection: AsyncConnection,
) -> None:
    async with AsyncSession(bind=database_connection) as session:
        actor = User(account_type="STAFF")
        session.add(actor)
        await session.flush()
        product = Product(created_by=actor.id)
        session.add(product)
        await session.flush()
        first = Sku(product_id=product.id, sku_code="FIRST")
        second = Sku(product_id=product.id, sku_code="SECOND")
        session.add_all([first, second])
        await session.flush()

        barcode = SkuBarcode(sku_id=first.id, scheme="GTIN", normalized_code="00036000291452")
        label = ProductLabelVersion(
            sku_id=first.id, version=1, is_packaged_food=True, created_by=actor.id
        )
        session.add_all([barcode, label])
        await session.flush()
        session.add(
            ProductVersion(
                sku_id=first.id,
                label_version_id=label.id,
                version=1,
                name="First pack",
                created_by=actor.id,
            )
        )
        await session.flush()

        assert await find_barcode_candidate(session, BarcodeScheme.GTIN, "036000291452") == first.id
        with pytest.raises(IntegrityError, match="uq_sku_barcodes_active_code"):
            async with session.begin_nested():
                session.add(
                    SkuBarcode(sku_id=second.id, scheme="GTIN", normalized_code="00036000291452")
                )
                await session.flush()

        with pytest.raises(IntegrityError, match="ForeignKeyViolationError"):
            async with session.begin_nested():
                session.add(
                    ProductVersion(
                        sku_id=second.id,
                        label_version_id=label.id,
                        version=1,
                        name="Second pack",
                        created_by=actor.id,
                    )
                )
                await session.flush()

        with pytest.raises(DBAPIError, match="Only pending correction details can change"):
            async with session.begin_nested():
                await session.execute(
                    text("UPDATE product_label_versions SET is_packaged_food = false")
                )

        barcode.retired_at = datetime.now(UTC)
        await session.flush()
        assert await find_barcode_candidate(session, BarcodeScheme.GTIN, "036000291452") is None

        session.add(SkuBarcode(sku_id=second.id, scheme="GTIN", normalized_code="00036000291452"))
        await session.flush()
        assert (
            await find_barcode_candidate(session, BarcodeScheme.GTIN, "036000291452") == second.id
        )
