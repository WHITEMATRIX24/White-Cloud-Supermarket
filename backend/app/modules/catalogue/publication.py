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
from app.modules.authenticity.service import product_decision, released_lot_ids
from app.modules.catalogue.decisions import approval, catalogue_gate
from app.modules.catalogue.models import (
    COMBO_CATEGORY_ID,
    VIRTUAL_TYPES,
    ProductVersion,
    Sku,
    SkuComboComponent,
)
from app.modules.catalogue.publication_models import (
    StoreListing,
    StorePriceSupersession,
    StorePriceVersion,
)
from app.modules.catalogue.versions import (
    LabelContent,
    assess_version,
    custom_offer,
    minimum_expiry,
)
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
    component_version_ids: list[UUID] = []
    component_labels: list[LabelContent] = []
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


def store_offer(sku: Sku) -> bool:
    return (
        sku.product_type in VIRTUAL_TYPES
        and sku.sku_code.startswith("COMBO-")
        and sku.combo_revision > 0
    )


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


async def component_offers(
    db: AsyncSession,
    store_id: UUID,
    sku: Sku,
    at: datetime,
    *,
    locked: bool = False,
) -> list[tuple[SkuComboComponent, CheckoutOffer]]:
    # Each part retains its own approved offer. Nested bundles are unsupported.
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
        if component is None or component.product_type not in {"STANDARD", "MANUFACTURER_COMBO"}:
            return []
        offer = await checkout_offer(db, store_id, row.component_sku_id, at, locked=locked)
        if offer is None or offer.item.available < row.quantity:
            return []
        offers.append(offer)
    return list(zip(rows, offers, strict=True))


def _round_combo_units(quantities, prices, target, total) -> list[int] | None:
    """Find whole-paise unit prices near the proportional split, with an exact total."""
    # Bound memory by recipe limits, independently of the amount in rupees.
    if len(quantities) > 20 or any(not 1 <= q <= 100 for q in quantities):
        return None
    ideals = [target * price for price in prices]
    floors = [n // total for n in ideals]
    ceilings = [(n + total - 1) // total for n in ideals]
    # Try floor/ceiling first. For an exact solution closest to the ideals,
    # no unit needs to move more than max(quantity) beyond that interval.
    # A larger deviation on a row of quantity q needs at least q opposite
    # unit steps. Some subset of q steps sums to a multiple of q (prefix
    # sums modulo q), so both deviations could be reduced together.
    radius = 0
    while True:
        low = [max(0, n - radius) for n in floors]
        high = [min(price, n + radius) for price, n in zip(prices, ceilings, strict=True)]
        needed = target - sum(q * n for q, n in zip(quantities, low, strict=True))
        # Bit k records whether the first rows can contribute k extra paise.
        reachable = [1]
        for i, q in enumerate(quantities):
            bits = reachable[-1]
            remaining = high[i] - low[i]
            step = 1
            while remaining:
                count = min(step, remaining)
                bits |= bits << (q * count)
                remaining -= count
                step *= 2
            reachable.append(bits)
        if (reachable[-1] >> needed) & 1:
            units = low.copy()
            for i in reversed(range(len(quantities))):
                q = quantities[i]
                choices = range(min(high[i] - low[i], needed // q) + 1)
                extra = min(
                    (k for k in choices if (reachable[i] >> (needed - k * q)) & 1),
                    key=lambda k: abs((low[i] + k) * total - ideals[i]),
                )
                units[i] += extra
                needed -= extra * q
            return units
        if radius >= max(quantities):
            return None
        radius = min(max(quantities), max(1, radius * 2))


def priced_parts(sku: Sku, components, price_paise: int) -> list[BundlePart]:
    if not components:
        return []
    rows, offers = zip(*components, strict=True)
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
    # Preserve existing valid allocations, including historical checkout quotes.
    if sku.product_type == "CUSTOM_COMBO" and any(
        share % row.quantity for row, share in zip(rows, shares, strict=True)
    ):
        quantities = [row.quantity for row in rows]
        units = _round_combo_units(
            quantities, [offer.item.price_paise for offer in offers], price_paise, total
        )
        if units is None:
            return []
        shares = [q * n for q, n in zip(quantities, units, strict=True)]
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
    components = await component_offers(db, store_id, sku, at, locked=locked)
    return priced_parts(sku, components, offer.item.price_paise)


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
    managed = sku is not None and store_offer(sku)
    if managed:
        # A virtual offer has no physical label or lots of its own. Each component
        # must pass the ordinary product, authenticity and released-lot checks.
        issues, policy, label = await assess_version(
            db, version, lock_policy=lock_policy or not require_enabled
        )
        if "LABEL_FIELDS_MISSING" in issues:
            issues.remove("LABEL_FIELDS_MISSING")
        decision = await approval(db, store_id, version.id)
        if decision and decision.outcome != "APPROVED":
            issues.append("VERSION_UNAPPROVED")
        verification = await product_decision(db, store_id, version.id)
        if verification and verification.outcome != "VERIFIED":
            issues.append("PRODUCT_UNVERIFIED")
    else:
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
    mrp = version.mrp_paise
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
    components = []
    if virtual:
        components = await component_offers(db, store_id, sku, at, locked=lock_policy)
        if components and (
            sku.combo_tax_mode == "PER_COMPONENT_INCLUSIVE"
            or all(
                offer.version.tax_classification_id == version.tax_classification_id
                for _, offer in components
            )
        ):
            if managed:
                mrp = sum(row.quantity * offer.item.mrp_paise for row, offer in components)
            available = min(offer.item.available // row.quantity for row, offer in components)
            if price and not priced_parts(sku, components, price.price_paise):
                issues.append("COMBO_PRICE_INVALID")
            if managed and len(components) == 1:
                label = components[0][1].item.label
            contents = [
                f"{row.quantity} x {offer.item.name}"
                + (f" ({row.free_quantity} free)" if row.free_quantity else "")
                for row, offer in components
            ]
        else:
            issues.append("COMBO_COMPONENTS_OR_PRICE_UNAVAILABLE")
    if price is None or mrp is None or price.price_paise > mrp:
        issues.append("PRICE_UNAVAILABLE")
    if available <= 0:
        issues.append("NO_ELIGIBLE_STOCK")
    if issues:
        return issues, None, []
    item = CatalogueItem(
        sku_id=sku.id,
        sku_code=sku.sku_code,
        product_type=sku.product_type,
        combo_contents=contents,
        component_labels=[offer.item.label for _, offer in components],
        component_version_ids=[offer.version.id for _, offer in components],
        combo_tax_mode=(
            "SAME_PRODUCT_INCLUSIVE"
            if managed and sku.product_type == "PROMOTIONAL_COMBO"
            else sku.combo_tax_mode
        ),
        product_version_id=version.id,
        category_id=COMBO_CATEGORY_ID if custom_offer(sku) else version.category_id,
        name=version.catalogue_name,
        brand=(
            components[0][1].item.brand
            if managed and len(components) == 1
            else version.catalogue_brand
        ),
        variant=version.catalogue_variant,
        net_quantity=version.net_quantity,
        quantity_unit=version.quantity_unit,
        mrp_paise=mrp,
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
    mrp = version.mrp_paise
    sku = await db.get(Sku, version.sku_id)
    if store_offer(sku):
        components = await component_offers(db, store_id, sku, datetime.now(UTC))
        if not components:
            raise CommandProblem(409, "COMBO_COMPONENT_UNAVAILABLE")
        mrp = sum(row.quantity * offer.item.mrp_paise for row, offer in components)
        if not priced_parts(sku, components, price_paise):
            raise CommandProblem(422, "COMBO_PRICE_INVALID")
    if mrp is None or price_paise > mrp:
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
