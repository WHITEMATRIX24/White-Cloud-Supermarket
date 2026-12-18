import json
from datetime import UTC, datetime
from typing import Annotated, Literal
from uuid import UUID, uuid4

from pydantic import BaseModel, ConfigDict, Field, StringConstraints, model_validator
from sqlalchemy import delete, func, select
from sqlalchemy.dialects.postgresql import insert
from sqlalchemy.ext.asyncio import AsyncSession

from app.core.problems import CommandProblem
from app.modules.audit.service import record_event
from app.modules.authenticity.service import product_decision
from app.modules.catalogue.barcodes import BarcodeScheme
from app.modules.catalogue.decisions import approval
from app.modules.catalogue.intake import materialize
from app.modules.catalogue.locks import lock_sku
from app.modules.catalogue.models import ProductVersion, Sku, SkuComboComponent
from app.modules.catalogue.publication import checkout_offer
from app.modules.catalogue.publication_models import (
    ProductVersionContributor,
    ProductVersionOrigin,
    StoreListing,
)
from app.modules.catalogue.versions import LabelContent, Text, VersionContent, scoped_version
from app.modules.inventory.eligibility import sku_has_lot_history

ProductType = Literal[
    "STANDARD", "MANUFACTURER_COMBO", "CUSTOM_COMBO", "PROMOTIONAL_COMBO", "PREASSEMBLED_COMBO"
]


class RecipePart(BaseModel):
    model_config = ConfigDict(extra="forbid")
    sku_code: Annotated[str, StringConstraints(strip_whitespace=True, min_length=1, max_length=64)]
    quantity: int = Field(strict=True, ge=1, le=100)
    free_quantity: int = Field(strict=True, ge=0, le=99)


class RecipeBody(BaseModel):
    model_config = ConfigDict(extra="forbid")
    product_type: ProductType
    combo_tax_mode: Literal["ZERO_ONLY", "PER_COMPONENT_INCLUSIVE"] = "ZERO_ONLY"
    combo_tax_review_ref: Annotated[Text, Field(max_length=120)] | None = None
    components: list[RecipePart] = Field(default_factory=list, max_length=20)
    reason: Text

    @model_validator(mode="after")
    def check_recipe(self):
        if self.combo_tax_mode == "PER_COMPONENT_INCLUSIVE":
            if self.product_type != "CUSTOM_COMBO" or not self.combo_tax_review_ref:
                raise ValueError("Custom combo component pricing requires a reviewed tax reference")
        elif self.combo_tax_review_ref is not None:
            raise ValueError("Tax reference requires component pricing mode")
        parts = self.components
        if len({part.sku_code for part in parts}) != len(parts):
            raise ValueError("Duplicate component")
        if self.product_type in {"STANDARD", "MANUFACTURER_COMBO"}:
            if parts:
                raise ValueError("Physical supplier packs do not have a store recipe")
        elif not parts:
            raise ValueError("At least one component is required")
        if self.product_type == "PROMOTIONAL_COMBO":
            if len(parts) != 1 or not 0 < parts[0].free_quantity < parts[0].quantity:
                raise ValueError("Promotion must have paid and free units of one SKU")
        elif any(part.free_quantity for part in parts):
            raise ValueError("Free units are only allowed for promotional combos")
        return self


class RecipeEdit(RecipeBody):
    store_id: UUID
    expected_revision: int = Field(strict=True, ge=0)


class RecipeCreate(RecipeBody):
    name: Annotated[Text, Field(max_length=200)]
    brand: Annotated[Text, Field(max_length=120)]
    category_id: UUID
    tax_classification_id: UUID
    mrp_paise: int = Field(strict=True, ge=1, le=2_147_483_647)
    is_packaged_food: bool


class RecipeResult(BaseModel):
    product_version_id: UUID
    sku_id: UUID
    sku_code: str
    product_type: ProductType
    revision: int


async def assembly_recipe(db: AsyncSession, store_id: UUID, version_id: UUID):
    version = await scoped_version(db, store_id, version_id)
    sku = await db.get(Sku, version.sku_id, populate_existing=True)
    if sku.product_type != "PREASSEMBLED_COMBO" or version.mrp_paise is None:
        raise CommandProblem(409, "ASSEMBLY_SKU_REQUIRED")
    rows = list(
        await db.scalars(select(SkuComboComponent).where(SkuComboComponent.combo_sku_id == sku.id))
    )
    if not rows or any(row.free_quantity for row in rows):
        raise CommandProblem(409, "ASSEMBLY_RECIPE_REQUIRED")
    return version, {row.component_sku_id: row.quantity for row in rows}


async def recipe_editable(db: AsyncSession, store_id: UUID, version: ProductVersion) -> bool:
    origin = await db.get(ProductVersionOrigin, version.id)
    if origin is None or origin.store_id != store_id:
        return False
    count = await db.scalar(
        select(func.count())
        .select_from(ProductVersion)
        .where(ProductVersion.sku_id == version.sku_id)
    )
    if count != 1 or await sku_has_lot_history(db, version.sku_id):
        return False
    if await db.scalar(
        select(StoreListing.id).where(StoreListing.sku_id == version.sku_id).limit(1)
    ):
        return False
    if await db.scalar(
        select(SkuComboComponent.combo_sku_id)
        .where(SkuComboComponent.component_sku_id == version.sku_id)
        .limit(1)
    ):
        return False
    return (
        await approval(db, store_id, version.id) is None
        and await product_decision(db, store_id, version.id) is None
    )


async def update_recipe(
    db: AsyncSession,
    store_id: UUID,
    version: ProductVersion,
    body: RecipeBody,
    expected_revision: int,
    actor_id: UUID,
    request_id: UUID,
) -> RecipeResult:
    codes = [part.sku_code for part in body.components]
    parts = {
        sku.sku_code: sku for sku in await db.scalars(select(Sku).where(Sku.sku_code.in_(codes)))
    }
    if len(parts) != len(codes):
        raise CommandProblem(422, "COMBO_COMPONENT_NOT_FOUND")
    for sku_id in sorted({version.sku_id, *(sku.id for sku in parts.values())}):
        await lock_sku(db, sku_id)
    await scoped_version(db, store_id, version.id)
    sku = await db.get(Sku, version.sku_id, populate_existing=True)
    if sku.combo_revision != expected_revision:
        raise CommandProblem(409, "COMBO_REVISION_CONFLICT")
    if not await recipe_editable(db, store_id, version):
        raise CommandProblem(409, "COMBO_RECIPE_LOCKED")
    for code in codes:
        component = await db.get(Sku, parts[code].id, populate_existing=True)
        if component.id == sku.id or component.product_type not in {
            "STANDARD",
            "MANUFACTURER_COMBO",
        }:
            raise CommandProblem(422, "COMBO_NESTED_OR_SELF_COMPONENT")
        offer = await checkout_offer(db, store_id, component.id, datetime.now(UTC))
        if offer is None:
            raise CommandProblem(409, "COMBO_COMPONENT_UNAVAILABLE", code)
        if (
            body.combo_tax_mode == "ZERO_ONLY"
            and body.product_type in {"CUSTOM_COMBO", "PROMOTIONAL_COMBO"}
            and (offer.version.tax_classification_id != version.tax_classification_id)
        ):
            raise CommandProblem(422, "COMBO_TAX_CONFIGURATION_REQUIRED")
    prior = list(
        await db.scalars(select(SkuComboComponent).where(SkuComboComponent.combo_sku_id == sku.id))
    )
    old = [
        {
            "sku_id": str(row.component_sku_id),
            "quantity": row.quantity,
            "free_quantity": row.free_quantity,
        }
        for row in prior
    ]
    old_type = sku.product_type
    await db.execute(delete(SkuComboComponent).where(SkuComboComponent.combo_sku_id == sku.id))
    db.add_all(
        SkuComboComponent(
            combo_sku_id=sku.id,
            component_sku_id=parts[part.sku_code].id,
            quantity=part.quantity,
            free_quantity=part.free_quantity,
        )
        for part in body.components
    )
    sku.product_type = body.product_type
    sku.combo_tax_mode = body.combo_tax_mode
    sku.combo_tax_review_ref = body.combo_tax_review_ref
    sku.combo_revision += 1
    await db.execute(
        insert(ProductVersionContributor)
        .values(product_version_id=version.id, user_id=actor_id)
        .on_conflict_do_nothing()
    )
    record_event(
        db,
        action="catalogue.combo.recipe",
        outcome="SUCCESS",
        target_type="sku",
        target_id=sku.id,
        actor_user_id=actor_id,
        store_id=store_id,
        request_id=request_id,
        facts={
            "previous_type": old_type,
            "previous_components": json.dumps(old, sort_keys=True),
            "recipe": body.model_dump_json(),
            "revision": str(sku.combo_revision),
        },
    )
    await db.flush()
    return RecipeResult(
        product_version_id=version.id,
        sku_id=sku.id,
        sku_code=sku.sku_code,
        product_type=sku.product_type,
        revision=sku.combo_revision,
    )


async def create_recipe(
    db: AsyncSession, store_id: UUID, body: RecipeCreate, actor_id: UUID, key: UUID
) -> RecipeResult:
    if body.product_type == "STANDARD":
        raise CommandProblem(422, "COMBO_TYPE_REQUIRED")
    version, _ = await materialize(
        db,
        store_id=store_id,
        actor_id=actor_id,
        contributors={actor_id},
        scheme=BarcodeScheme.INTERNAL,
        code="COMBO-" + uuid4().hex.upper(),
        sku_id=None,
        base=None,
        data=VersionContent(
            name=body.name,
            brand=body.brand,
            category_id=body.category_id,
            tax_classification_id=body.tax_classification_id,
            net_quantity=1,
            quantity_unit="pack",
            mrp_paise=body.mrp_paise,
            label=LabelContent(is_packaged_food=body.is_packaged_food, declarations={}),
        ),
    )
    return await update_recipe(db, store_id, version, body, 0, actor_id, key)
