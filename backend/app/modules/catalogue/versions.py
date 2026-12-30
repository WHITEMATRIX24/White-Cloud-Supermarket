from datetime import date, datetime, timedelta
from decimal import Decimal
from typing import Annotated, Literal, Self
from uuid import UUID
from zoneinfo import ZoneInfo, ZoneInfoNotFoundError

from pydantic import (
    BaseModel,
    ConfigDict,
    Field,
    StringConstraints,
    ValidationError,
    model_validator,
)
from sqlalchemy import func, select
from sqlalchemy.ext.asyncio import AsyncSession

from app.core.problems import CommandProblem
from app.modules.catalogue.locks import lock_sku as lock_sku
from app.modules.catalogue.models import (
    COMBO_CATEGORY_ID,
    Category,
    Product,
    ProductLabelVersion,
    ProductVersion,
    Sku,
)
from app.modules.catalogue.publication_models import (
    CategoryPublicationPolicy,
    ProductVersionContributor,
    ProductVersionOrigin,
)
from app.modules.ingestion.review import has_submitted_version, is_withdrawn_version
from app.modules.inventory.eligibility import has_version_lots
from app.modules.taxation.classifications import classification_exists

Text = Annotated[str, StringConstraints(strip_whitespace=True, min_length=1, max_length=500)]
DeclarationKey = Literal[
    "manufacturer",
    "importer",
    "country_of_origin",
    "storage_instructions",
    "consumer_care",
    "ingredients",
    "nutrition",
    "nutrition_basis",
    "serving_size",
    "allergens",
    "may_contain",
    "veg_non_veg",
    "fssai",
]
DeclarationState = Literal["CAPTURED", "NOT_DECLARED", "NOT_APPLICABLE", "UNCAPTURED"]


class Nutrient(BaseModel):
    model_config = ConfigDict(extra="forbid")
    name: Text
    value: Text
    unit: Text
    percent_rda: Text | None = None


class Declaration(BaseModel):
    model_config = ConfigDict(extra="forbid")
    state: DeclarationState
    value: Text | list[Text] | list[Nutrient] | None = None

    @model_validator(mode="after")
    def require_value(self) -> Self:
        if (self.state == "CAPTURED") != (self.value is not None):
            raise ValueError("A captured declaration must have a value")
        return self


class LabelContent(BaseModel):
    model_config = ConfigDict(extra="forbid")
    is_packaged_food: bool
    declarations: dict[DeclarationKey, Declaration]

    @model_validator(mode="after")
    def validate_values(self) -> Self:
        for key, entry in self.declarations.items():
            if entry.state != "CAPTURED":
                continue
            value = entry.value
            if key == "nutrition":
                valid = (
                    isinstance(value, list)
                    and bool(value)
                    and all(isinstance(i, Nutrient) for i in value)
                )
            elif key in ("ingredients", "allergens", "may_contain"):
                valid = isinstance(value, list) and all(isinstance(i, str) for i in value)
                valid = valid and (key != "ingredients" or bool(value))
            else:
                valid = isinstance(value, str)
            if not valid:
                raise ValueError(f"Invalid captured value for {key}")
        return self


class VersionContent(BaseModel):
    model_config = ConfigDict(extra="forbid")
    name: Annotated[Text, Field(max_length=200)]
    brand: Annotated[Text, Field(max_length=120)] | None = None
    variant: Annotated[Text, Field(max_length=120)] | None = None
    category_id: UUID | None = None
    tax_classification_id: UUID | None = None
    net_quantity: Decimal | None = Field(default=None, gt=0, max_digits=12, decimal_places=4)
    quantity_unit: Annotated[Text, Field(max_length=16)] | None = None
    mrp_paise: int | None = Field(default=None, ge=0, le=2_147_483_647, strict=True)
    label: LabelContent | None = None

    @model_validator(mode="after")
    def validate_quantity(self) -> Self:
        if (self.net_quantity is None) != (self.quantity_unit is None):
            raise ValueError("Net quantity and unit must be provided together")
        return self


async def scoped_version(db: AsyncSession, store_id: UUID, version_id: UUID) -> ProductVersion:
    version = await db.get(ProductVersion, version_id)
    origin = await db.get(ProductVersionOrigin, version_id)
    if (
        version is None
        or await is_withdrawn_version(db, store_id, version_id)
        or not (
            (origin is not None and origin.store_id == store_id)
            or await has_version_lots(db, store_id, version_id)
            or await has_submitted_version(db, store_id, version_id)
        )
    ):
        raise CommandProblem(404, "VERSION_NOT_FOUND")
    return version


async def version_contributors(db: AsyncSession, version: ProductVersion) -> set[UUID]:
    label = await db.get(ProductLabelVersion, version.label_version_id)
    contributors = set(
        await db.scalars(
            select(ProductVersionContributor.user_id).where(
                ProductVersionContributor.product_version_id == version.id
            )
        )
    )
    return contributors | {version.created_by, label.created_by}


async def validate_version_references(db: AsyncSession, data: VersionContent) -> None:
    if data.category_id is not None and await db.get(Category, data.category_id) is None:
        raise CommandProblem(422, "CATEGORY_NOT_FOUND")
    if data.tax_classification_id is not None and not await classification_exists(
        db, data.tax_classification_id
    ):
        raise CommandProblem(422, "TAX_CLASSIFICATION_NOT_FOUND")


async def create_revision(
    db: AsyncSession, base: ProductVersion, store_id: UUID, actor_id: UUID, data: VersionContent
) -> ProductVersion:
    await validate_version_references(db, data)
    latest = await db.scalar(
        select(func.max(ProductVersion.version)).where(ProductVersion.sku_id == base.sku_id)
    )
    if latest != base.version:
        raise CommandProblem(409, "REVISION_CONFLICT")
    label_id = base.label_version_id
    if data.label is not None:
        last_label = await db.scalar(
            select(func.max(ProductLabelVersion.version)).where(
                ProductLabelVersion.sku_id == base.sku_id
            )
        )
        label = ProductLabelVersion(
            sku_id=base.sku_id,
            version=(last_label or 0) + 1,
            created_by=actor_id,
            is_packaged_food=data.label.is_packaged_food,
            declarations=data.label.model_dump(mode="json")["declarations"],
        )
        db.add(label)
        await db.flush()
        label_id = label.id
    version = ProductVersion(
        sku_id=base.sku_id,
        label_version_id=label_id,
        version=base.version + 1,
        created_by=actor_id,
        **data.model_dump(exclude={"label"}),
    )
    db.add(version)
    await db.flush()
    db.add(
        ProductVersionOrigin(
            product_version_id=version.id,
            sku_id=base.sku_id,
            store_id=store_id,
            predecessor_id=base.id,
        )
    )
    contributors = (await version_contributors(db, base)) | {actor_id}
    db.add_all(
        ProductVersionContributor(product_version_id=version.id, user_id=user_id)
        for user_id in contributors
    )
    return version


def required_label_fields(
    food: bool, policy: CategoryPublicationPolicy | None
) -> dict[str, list[str]]:
    required = dict(policy.declarations) if policy else {}
    required["manufacturer"] = ["CAPTURED"]
    if food:
        for key in (
            "ingredients",
            "nutrition",
            "nutrition_basis",
            "allergens",
            "veg_non_veg",
            "fssai",
        ):
            required[key] = ["CAPTURED"]
    return required


def missing_label_fields(
    label: LabelContent, policy: CategoryPublicationPolicy | None
) -> list[str]:
    return sorted(
        key
        for key, states in required_label_fields(label.is_packaged_food, policy).items()
        if key not in label.declarations
        or label.declarations[key].state not in states
        or label.declarations[key].state == "UNCAPTURED"
    )


def custom_offer(sku: Sku) -> bool:
    return (
        sku.product_type == "CUSTOM_COMBO"
        and sku.sku_code.startswith("COMBO-")
        and sku.combo_revision > 0
    )


async def assess_version(
    db: AsyncSession, version: ProductVersion, *, lock_policy: bool = False
) -> tuple[list[str], CategoryPublicationPolicy | None, LabelContent | None]:
    sku = await db.get(Sku, version.sku_id)
    product = await db.get(Product, sku.product_id)
    category_id = COMBO_CATEGORY_ID if custom_offer(sku) else version.category_id
    category = await db.get(Category, category_id) if category_id else None
    policy = (
        await db.get(
            CategoryPublicationPolicy,
            category.id,
            with_for_update={"read": True} if lock_policy else None,
        )
        if category and category.is_active
        else None
    )
    row = await db.get(ProductLabelVersion, version.label_version_id)
    issues = []
    if not (product.is_active and sku.is_active and sku.sku_code.strip()):
        issues.append("INACTIVE_CATALOGUE_ITEM")
    if (
        not all(
            (
                version.name.strip(),
                version.brand,
                version.net_quantity,
                version.quantity_unit,
                version.tax_classification_id or custom_offer(sku),
            )
        )
        or version.mrp_paise is None
    ):
        issues.append("PRODUCT_DATA_INCOMPLETE")
    if policy is None:
        issues.append("CATEGORY_POLICY_MISSING")
    try:
        label = LabelContent(is_packaged_food=row.is_packaged_food, declarations=row.declarations)
    except ValidationError:
        return [*issues, "LABEL_INVALID"], policy, None
    if missing_label_fields(label, policy):
        issues.append("LABEL_FIELDS_MISSING")
    return issues, policy, label


def minimum_expiry(now: datetime, timezone: str, policy: CategoryPublicationPolicy) -> date:
    return store_date(now, timezone) + timedelta(days=max(1, policy.min_shelf_life_days))


def store_date(now: datetime, timezone: str) -> date:
    try:
        return now.astimezone(ZoneInfo(timezone)).date()
    except ZoneInfoNotFoundError as error:
        raise CommandProblem(409, "INVALID_STORE_TIMEZONE") from error


async def shelf_life_policy(
    db: AsyncSession, version_id: UUID, label_id: UUID, *, lock: bool = False
) -> tuple[CategoryPublicationPolicy | None, bool]:
    version = await db.get(ProductVersion, version_id)
    label = await db.get(ProductLabelVersion, label_id)
    policy = None
    if version and version.category_id:
        policy = await db.get(
            CategoryPublicationPolicy,
            version.category_id,
            populate_existing=True,
            with_for_update={"read": True} if lock else None,
        )
    return policy, bool(label and label.is_packaged_food)


async def inventory_product_names(
    db: AsyncSession, version_ids: set[UUID], sku_ids: set[UUID]
) -> tuple[dict[UUID, str], dict[UUID, str]]:
    """Resolve exact batch versions and the latest name for SKU-level findings."""
    versions = {}
    products = {}
    if version_ids:
        rows = await db.scalars(select(ProductVersion).where(ProductVersion.id.in_(version_ids)))
        versions = {row.id: row.catalogue_name for row in rows}
    if sku_ids:
        latest = (
            select(ProductVersion.sku_id, func.max(ProductVersion.version).label("version"))
            .where(ProductVersion.sku_id.in_(sku_ids))
            .group_by(ProductVersion.sku_id)
            .subquery()
        )
        rows = await db.scalars(
            select(ProductVersion).join(
                latest,
                (ProductVersion.sku_id == latest.c.sku_id)
                & (ProductVersion.version == latest.c.version),
            )
        )
        products = {row.sku_id: row.catalogue_name for row in rows}
    return versions, products
