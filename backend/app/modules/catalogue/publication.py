from dataclasses import dataclass
from datetime import UTC, datetime
from decimal import Decimal
from typing import Literal
from uuid import UUID

from pydantic import BaseModel
from sqlalchemy import func, select
from sqlalchemy.ext.asyncio import AsyncSession

from app.core.config import settings
from app.core.problems import CommandProblem
from app.modules.audit.service import record_event
from app.modules.authenticity.service import released_lot_ids
from app.modules.catalogue.decisions import catalogue_gate
from app.modules.catalogue.models import VIRTUAL_TYPES, ProductVersion, Sku, SkuComboComponent
from app.modules.catalogue.publication_models import (
    StoreListing,
    StorePriceSupersession,
    StorePriceVersion,
)
from app.modules.catalogue.versions import LabelContent, minimum_expiry
from app.modules.inventory.eligibility import meets_shelf_life, sellable_lots
from app.modules.inventory.models import Lot
from app.modules.platform.stores import active_store_timezone


@dataclass(frozen=True)
class BundlePart:
    sku_id: UUID
    quantity: int
    free_quantity: int
    unit_price_paise: int
    offer: "CheckoutOffer"


class CatalogueItem(BaseModel):
    sku_id: UUID
    sku_code: str
    product_type: str = "STANDARD"
    combo_contents: list[str] = []
    combo_tax_mode: str = "ZERO_ONLY"
    product_version_id: UUID
    category_id: UUID
    name: str
    brand: str
    variant: str | None
    net_quantity: Decimal
    quantity_unit: str
    mrp_paise: int
    price_paise: int
    currency: Literal["INR"]
    available: int
    store_id: UUID | None = None
    label: LabelContent


@dataclass(frozen=True)
class CheckoutOffer:
    item: CatalogueItem
    version: ProductVersion
    price_version_id: UUID


async def checkout_offer(
    db: AsyncSession,
    store_id: UUID,
    sku_id: UUID,
    at: datetime,
    *,
    locked: bool = False,
) -> CheckoutOffer | None:
    listing = await store_listing(db, store_id, sku_id)
    if listing is None or not listing.enabled:
        return None
    version = await db.get(ProductVersion, listing.product_version_id)
    if version is None:
        return None
    _, item, _ = await _publication(db, store_id, version, listing, at, True, lock_policy=locked)
    price = await current_price(db, listing, version.id, at) if item else None
    return CheckoutOffer(item, version, price.id) if item and price else None


async def bundle_parts(
    db: AsyncSession,
    store_id: UUID,
    sku: Sku,
    price_paise: int,
    at: datetime,
    *,
    locked: bool = False,
) -> list[BundlePart]:
    # Local checkout pilot: no nested bundles, mixed tax classifications, or
    # rounding of a unit price. Each part retains its own approved offer.
    if settings.app_env not in {"local", "test"} or sku.product_type not in VIRTUAL_TYPES:
        return []
    rows = list(
        await db.scalars(
            select(SkuComboComponent)
            .where(SkuComboComponent.combo_sku_id == sku.id)
            .order_by(SkuComboComponent.component_sku_id)
        )
    )
    if not rows or len(rows) > 20:
        return []
    offers = []
    for row in rows:
        component = await db.get(Sku, row.component_sku_id)
        if component is None or component.product_type in VIRTUAL_TYPES:
            return []
        offer = await checkout_offer(db, store_id, row.component_sku_id, at, locked=locked)
        if offer is None or offer.item.available < row.quantity:
            return []
        offers.append(offer)
    weights = [
        row.quantity * offer.item.price_paise for row, offer in zip(rows, offers, strict=True)
    ]
    total = sum(weights)
    if total <= 0 or price_paise <= 0 or price_paise > total:
        return []
    if sku.product_type == "PROMOTIONAL_COMBO":
        row = rows[0]
        if len(rows) != 1 or not 0 < row.free_quantity < row.quantity:
            return []
        if price_paise != (row.quantity - row.free_quantity) * offers[0].item.price_paise:
            return []
    elif any(row.free_quantity for row in rows):
        return []
    shares = [price_paise * weight // total for weight in weights]
    remaining = price_paise - sum(shares)
    priority = sorted(range(len(rows)), key=lambda i: (-(price_paise * weights[i] % total), i))
    for i in priority[:remaining]:
        shares[i] += 1
    result = []
    for row, offer, share in zip(rows, offers, shares, strict=True):
        if share % row.quantity or share // row.quantity > offer.item.price_paise:
            return []
        result.append(
            BundlePart(
                row.component_sku_id, row.quantity, row.free_quantity, share // row.quantity, offer
            )
        )
    return result


async def checkout_bundle_parts(
    db: AsyncSession, store_id: UUID, offer: CheckoutOffer, at: datetime, *, locked: bool = False
) -> list[BundlePart]:
    sku = await db.get(Sku, offer.item.sku_id)
    if sku is None:
        return []
    return await bundle_parts(db, store_id, sku, offer.item.price_paise, at, locked=locked)


async def store_listing(db: AsyncSession, store_id: UUID, sku_id: UUID) -> StoreListing | None:
    return await db.scalar(
        select(StoreListing)
        .where(StoreListing.store_id == store_id, StoreListing.sku_id == sku_id)
        .execution_options(populate_existing=True)
    )


async def current_price(
    db: AsyncSession, listing: StoreListing, version_id: UUID, at: datetime
) -> StorePriceVersion | None:
    prices = (
        await db.scalars(
            select(StorePriceVersion)
            .outerjoin(
                StorePriceSupersession, StorePriceSupersession.price_id == StorePriceVersion.id
            )
            .where(
                StorePriceVersion.listing_id == listing.id,
                StorePriceVersion.starts_at <= at,
                func.coalesce(StorePriceSupersession.effective_at, StorePriceVersion.ends_at) > at,
            )
            .limit(2)
        )
    ).all()
    return prices[0] if len(prices) == 1 and prices[0].product_version_id == version_id else None


async def publication_status(
    db: AsyncSession,
    store_id: UUID,
    version: ProductVersion,
    listing: StoreListing | None,
    *,
    at: datetime,
    require_enabled: bool = True,
) -> tuple[list[str], CatalogueItem | None]:
    issues, item, _ = await _publication(db, store_id, version, listing, at, require_enabled)
    return issues, item


async def eligible_allocation_lots(
    db: AsyncSession, store_id: UUID, version: ProductVersion, *, at: datetime
) -> list[Lot]:
    """Return current FEFO candidates. Call again under stock locks before allocating."""
    listing = await store_listing(db, store_id, version.sku_id)
    _, _, lots = await _publication(db, store_id, version, listing, at, True)
    return lots


async def _publication(
    db: AsyncSession,
    store_id: UUID,
    version: ProductVersion,
    listing: StoreListing | None,
    at: datetime,
    require_enabled: bool,
    *,
    lock_policy: bool = False,
) -> tuple[list[str], CatalogueItem | None, list[Lot]]:
    sku = await db.get(Sku, version.sku_id)
    issues, policy, label = await catalogue_gate(
        db, store_id, version, lock_policy=lock_policy or not require_enabled
    )
    virtual = sku is not None and sku.product_type in VIRTUAL_TYPES
    if virtual and settings.app_env not in {"local", "test"}:
        issues.append("COMBO_COMPONENT_CHECKOUT_NOT_ENABLED")
    timezone = await active_store_timezone(db, store_id)
    if not timezone:
        issues.append("STORE_INACTIVE")
    if require_enabled and (
        listing is None or not listing.enabled or listing.product_version_id != version.id
    ):
        issues.append("LISTING_DISABLED")
    price = await current_price(db, listing, version.id, at) if listing else None
    if price is None or version.mrp_paise is None or price.price_paise > version.mrp_paise:
        issues.append("PRICE_UNAVAILABLE")
    eligible = []
    if not virtual and timezone and policy and label and version.mrp_paise is not None:
        lots = await sellable_lots(
            db, store_id, version.id, version.label_version_id, version.mrp_paise
        )
        released = await released_lot_ids(db, [lot.id for lot in lots])
        try:
            earliest = minimum_expiry(at, timezone, policy)
        except CommandProblem:
            issues.append("INVALID_STORE_TIMEZONE")
        else:
            eligible = [
                lot
                for lot in lots
                if lot.id in released
                and meets_shelf_life(
                    lot.expires_on, earliest, policy.expiry_required or label.is_packaged_food
                )
            ]
    contents = []
    available = sum(lot.sellable_on_hand - lot.reserved for lot in eligible)
    if virtual and not issues and price is not None:
        parts = await bundle_parts(db, store_id, sku, price.price_paise, at, locked=lock_policy)
        if parts and (
            sku.combo_tax_mode == "PER_COMPONENT_INCLUSIVE"
            or all(
                part.offer.version.tax_classification_id == version.tax_classification_id
                for part in parts
            )
        ):
            available = min(part.offer.item.available // part.quantity for part in parts)
            contents = [
                f"{part.quantity} x {part.offer.item.name}"
                + (f" ({part.free_quantity} free)" if part.free_quantity else "")
                for part in parts
            ]
        else:
            issues.append("COMBO_COMPONENTS_OR_PRICE_UNAVAILABLE")
    if available <= 0:
        issues.append("NO_ELIGIBLE_STOCK")
    if issues:
        return issues, None, []
    item = CatalogueItem(
        sku_id=sku.id,
        sku_code=sku.sku_code,
        product_type=sku.product_type,
        combo_contents=contents,
        combo_tax_mode=sku.combo_tax_mode,
        product_version_id=version.id,
        category_id=version.category_id,
        name=version.catalogue_name,
        brand=version.catalogue_brand,
        variant=version.catalogue_variant,
        net_quantity=version.net_quantity,
        quantity_unit=version.quantity_unit,
        mrp_paise=version.mrp_paise,
        price_paise=price.price_paise,
        currency=price.currency,
        available=available,
        store_id=store_id,
        label=label,
    )
    return [], item, eligible


async def listing_or_create(
    db: AsyncSession, store_id: UUID, version: ProductVersion, expected_revision: int
) -> StoreListing:
    listing = await store_listing(db, store_id, version.sku_id)
    if (listing.revision if listing else 0) != expected_revision:
        raise CommandProblem(409, "REVISION_CONFLICT")
    if listing is None:
        listing = StoreListing(
            store_id=store_id, sku_id=version.sku_id, product_version_id=version.id
        )
        db.add(listing)
        await db.flush()
    return listing


async def change_listing(
    db: AsyncSession,
    store_id: UUID,
    version: ProductVersion,
    *,
    enabled: bool,
    expected_revision: int,
    actor_id: UUID,
    request_id: UUID,
    reason: str,
) -> StoreListing:
    listing = await listing_or_create(db, store_id, version, expected_revision)
    old_version = listing.product_version_id
    previously_enabled = listing.enabled
    if enabled:
        issues, _ = await publication_status(
            db, store_id, version, listing, at=datetime.now(UTC), require_enabled=False
        )
        if issues:
            raise CommandProblem(409, "PUBLICATION_INELIGIBLE", *issues)
        listing.product_version_id = version.id
    elif version.id != old_version:
        raise CommandProblem(409, "REVISION_CONFLICT")
    listing.enabled = enabled
    listing.revision += 1
    record_event(
        db,
        action="catalogue.listing.enable" if enabled else "catalogue.listing.disable",
        outcome="SUCCESS",
        target_type="store_listing",
        target_id=listing.id,
        actor_user_id=actor_id,
        store_id=store_id,
        request_id=request_id,
        facts={
            "previous_version_id": str(old_version),
            "version_id": str(listing.product_version_id),
            "previously_enabled": previously_enabled,
            "revision": str(listing.revision),
            "reason": reason,
        },
    )
    return listing


async def schedule_price(
    db: AsyncSession,
    store_id: UUID,
    version: ProductVersion,
    *,
    expected_revision: int,
    actor_id: UUID,
    request_id: UUID,
    reason: str,
    price_paise: int,
    starts_at: datetime,
    ends_at: datetime,
    replace_price_id: UUID | None = None,
) -> tuple[StorePriceVersion, int]:
    if version.mrp_paise is None or price_paise > version.mrp_paise:
        raise CommandProblem(422, "PRICE_EXCEEDS_MRP")
    listing = await listing_or_create(db, store_id, version, expected_revision)
    # Replacing an active price is explicit and preserves its historical effective interval.
    if replace_price_id is not None:
        starts_at = datetime.now(UTC)
        prior = await current_price(db, listing, version.id, starts_at)
        if prior is None or prior.id != replace_price_id:
            raise CommandProblem(409, "PRICE_REVISION_CONFLICT")
        if starts_at <= prior.starts_at or ends_at <= starts_at:
            raise CommandProblem(422, "INVALID_PRICE_INTERVAL")
        db.add(
            StorePriceSupersession(
                price_id=prior.id,
                effective_at=starts_at,
                actor_user_id=actor_id,
                reason=reason,
            )
        )
        await db.flush()
    overlap = await db.scalar(
        select(StorePriceVersion.id)
        .outerjoin(StorePriceSupersession, StorePriceSupersession.price_id == StorePriceVersion.id)
        .where(
            StorePriceVersion.listing_id == listing.id,
            StorePriceVersion.starts_at < ends_at,
            func.coalesce(StorePriceSupersession.effective_at, StorePriceVersion.ends_at)
            > starts_at,
        )
        .limit(1)
    )
    if overlap:
        raise CommandProblem(409, "PRICE_INTERVAL_OVERLAP")
    price = StorePriceVersion(
        listing_id=listing.id,
        sku_id=version.sku_id,
        product_version_id=version.id,
        price_paise=price_paise,
        currency="INR",
        starts_at=starts_at,
        ends_at=ends_at,
        actor_user_id=actor_id,
        reason=reason,
    )
    db.add(price)
    listing.revision += 1
    await db.flush()
    record_event(
        db,
        action="catalogue.price.schedule",
        outcome="SUCCESS",
        target_type="store_price",
        target_id=price.id,
        actor_user_id=actor_id,
        store_id=store_id,
        request_id=request_id,
        facts={
            "price_paise": str(price_paise),
            "version_id": str(version.id),
            "reason": reason,
            **(
                {"replaces_price_id": str(replace_price_id), "effective_at": starts_at.isoformat()}
                if replace_price_id
                else {}
            ),
        },
    )
    return price, listing.revision
