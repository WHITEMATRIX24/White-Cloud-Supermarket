"""Local rollback-only tests of recipe authoring and receipt guards."""

import asyncio
from uuid import UUID, uuid4

from sqlalchemy import select

import app.main  # noqa: F401 - initialize application models before standalone checks
from app.core.config import settings
from app.core.problems import CommandProblem
from app.db.session import SessionFactory
from app.modules.catalogue.combo_recipes import (
    RecipeCreate,
    RecipeEdit,
    create_recipe,
    update_recipe,
)
from app.modules.catalogue.models import ProductVersion, Sku, SkuComboComponent
from app.modules.catalogue.receiving import physical_receipt_allowed
from app.modules.catalogue.versions import version_contributors

STORE = UUID("51f0b227-f868-465d-9ad5-6782bea264ef")
MANAGER = UUID("79120796-0d1a-4d79-b1c5-479cf53e79b1")


async def main():
    assert settings.app_env == "local"
    async with SessionFactory() as db:
        try:
            original = await db.scalar(
                select(ProductVersion).join(Sku).where(Sku.sku_code == "DEMO-COMBO-1")
            )
            body = RecipeCreate(
                product_type="CUSTOM_COMBO",
                components=[{"sku_code": "DEMO-COMBO-1", "quantity": 2, "free_quantity": 0}],
                name="Rollback combo",
                brand="White Cloud test",
                category_id=original.category_id,
                tax_classification_id=original.tax_classification_id,
                mrp_paise=10000,
                is_packaged_food=False,
                reason="Regression test",
            )
            result = await create_recipe(db, STORE, body, MANAGER, uuid4())
            version = await db.get(ProductVersion, result.product_version_id)
            assert result.revision == 1 and MANAGER in await version_contributors(db, version)
            assert not await physical_receipt_allowed(db, result.sku_id)
            edit = RecipeEdit(
                store_id=STORE,
                expected_revision=1,
                product_type="PROMOTIONAL_COMBO",
                components=[{"sku_code": "DEMO-COMBO-1", "quantity": 3, "free_quantity": 1}],
                reason="Regression test update",
            )
            updated = await update_recipe(db, STORE, version, edit, 1, MANAGER, uuid4())
            assert updated.revision == 2
            component = await db.scalar(
                select(SkuComboComponent).where(SkuComboComponent.combo_sku_id == result.sku_id)
            )
            assert component.quantity == 3 and component.free_quantity == 1
            for target, expected, error in (
                (version, 1, "COMBO_REVISION_CONFLICT"),
                (original, 0, "COMBO_RECIPE_LOCKED"),
            ):
                try:
                    await update_recipe(db, STORE, target, edit, expected, MANAGER, uuid4())
                except CommandProblem as exc:
                    assert exc.code == error, exc.code
                else:
                    raise AssertionError("Unsafe recipe change accepted")
            print(
                "PASS: draft created and edited; contributor recorded; virtual "
                "receipts, stale edits and live edits rejected"
            )
        finally:
            await db.rollback()


if __name__ == "__main__":
    asyncio.run(main())
