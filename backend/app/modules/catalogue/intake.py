from uuid import UUID

from pydantic import ValidationError
from sqlalchemy import select
from sqlalchemy.dialects.postgresql import insert
from sqlalchemy.ext.asyncio import AsyncSession

from app.core.problems import CommandProblem
from app.modules.audit.service import record_event
from app.modules.authenticity.service import product_decision
from app.modules.catalogue.barcodes import BarcodeScheme, find_barcode_candidate
from app.modules.catalogue.decisions import approval
from app.modules.catalogue.models import (
    Product,
    ProductLabelVersion,
    ProductVersion,
    Sku,
    SkuBarcode,
)
from app.modules.catalogue.publication_models import ProductVersionContributor, ProductVersionOrigin
from app.modules.catalogue.versions import (
    LabelContent,
    VersionContent,
    create_revision,
    validate_version_references,
    version_contributors,
)


async def intake_versions(db: AsyncSession, store_id: UUID, scheme: BarcodeScheme, code: str):
    sku_id = await find_barcode_candidate(db, scheme, code)
    if sku_id is None:
        return None, None, None
    versions = (
        await db.scalars(
            select(ProductVersion)
            .where(ProductVersion.sku_id == sku_id)
            .order_by(ProductVersion.version.desc())
        )
    ).all()
    approved = None
    for version in versions:
        decision = await approval(db, store_id, version.id)
        if decision is not None and decision.outcome == "APPROVED":
            auth = await product_decision(db, store_id, version.id)
            if auth is None or auth.outcome not in ("HELD", "REJECTED"):
                approved = version
                break
    return sku_id, approved, versions[0] if versions else None


async def intake_snapshot(db: AsyncSession, version: ProductVersion) -> VersionContent:
    row = await db.get(ProductLabelVersion, version.label_version_id)
    try:
        label = LabelContent(is_packaged_food=row.is_packaged_food, declarations=row.declarations)
    except ValidationError as error:
        raise CommandProblem(409, "INVALID_EXISTING_LABEL") from error
    return VersionContent(
        name=version.name,
        brand=version.brand,
        variant=version.variant,
        category_id=version.category_id,
        tax_classification_id=version.tax_classification_id,
        net_quantity=version.net_quantity,
        quantity_unit=version.quantity_unit,
        mrp_paise=version.mrp_paise,
        label=label,
    )


async def materialize(
    db: AsyncSession,
    *,
    store_id: UUID,
    actor_id: UUID,
    contributors: set[UUID],
    scheme: BarcodeScheme,
    code: str,
    sku_id: UUID | None,
    base: ProductVersion | None,
    data: VersionContent,
    manufacturer_pack: bool = False,
) -> tuple[ProductVersion, bool]:
    if base is not None:
        previous = await intake_snapshot(db, base)
        if data == previous:
            return base, False
        old_contributors = await version_contributors(db, base)
        change = data if data.label != previous.label else data.model_copy(update={"label": None})
        version = await create_revision(db, base, store_id, actor_id, change)
        extra = contributors - old_contributors - {actor_id}
    else:
        await validate_version_references(db, data)
        if sku_id is None:
            product = Product(created_by=actor_id)
            db.add(product)
            await db.flush()
            sku = Sku(
                product_id=product.id,
                product_type="MANUFACTURER_COMBO" if manufacturer_pack else "STANDARD",
                sku_code=code if scheme == BarcodeScheme.INTERNAL else f"GTIN-{code}",
            )
            db.add(sku)
            await db.flush()
            sku_id = sku.id
            db.add(SkuBarcode(sku_id=sku_id, scheme=scheme, normalized_code=code))
        from sqlalchemy import func

        last_label_version = await db.scalar(
            select(func.max(ProductLabelVersion.version)).where(
                ProductLabelVersion.sku_id == sku_id
            )
        )
        label = ProductLabelVersion(
            sku_id=sku_id,
            version=(last_label_version or 0) + 1,
            created_by=actor_id,
            is_packaged_food=data.label.is_packaged_food,
            declarations=data.label.model_dump(mode="json")["declarations"],
        )
        db.add(label)
        await db.flush()
        version = ProductVersion(
            sku_id=sku_id,
            label_version_id=label.id,
            version=1,
            created_by=actor_id,
            **data.model_dump(exclude={"label"}),
        )
        db.add(version)
        await db.flush()
        db.add(
            ProductVersionOrigin(product_version_id=version.id, sku_id=sku_id, store_id=store_id)
        )
        extra = contributors | {actor_id}
    db.add_all(
        ProductVersionContributor(product_version_id=version.id, user_id=user_id)
        for user_id in extra
    )
    return version, True


async def overwrite_pending(db, *, version, data, store_id, actor_id, contributors, request_id):
    from app.modules.ingestion.corrections import assert_pending_editable

    await assert_pending_editable(db, version, store_id)
    await validate_version_references(db, data)
    previous = await intake_snapshot(db, version)
    if previous == data:
        return version, False
    label = await db.get(ProductLabelVersion, version.label_version_id)
    if data.label != previous.label:
        label.is_packaged_food = data.label.is_packaged_food
        label.declarations = data.label.model_dump(mode="json")["declarations"]
    for key, value in data.model_dump(exclude={"label"}).items():
        setattr(version, key, value)
    # Preserve the same identity and lot references; physical MRP still requires verification.
    await db.flush()
    for uid in contributors | {actor_id}:
        await db.execute(
            insert(ProductVersionContributor)
            .values(product_version_id=version.id, user_id=uid)
            .on_conflict_do_nothing()
        )
    changed = [
        k
        for k, v in data.model_dump(mode="json").items()
        if v != previous.model_dump(mode="json").get(k)
    ]
    record_event(
        db,
        action="catalogue.pending_correction",
        outcome="SUCCESS",
        target_type="product_version",
        target_id=version.id,
        actor_user_id=actor_id,
        store_id=store_id,
        request_id=request_id,
        facts={"changed_fields": ", ".join(changed)},
    )
    return version, False
