from collections import Counter
from datetime import UTC, datetime, timedelta
from uuid import UUID

from pydantic import BaseModel, ConfigDict, Field
from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession

from app.core.config import settings
from app.core.problems import CommandProblem
from app.modules.audit.service import record_event
from app.modules.catalogue.publication import VIRTUAL_TYPES, checkout_bundle_parts, checkout_offer
from app.modules.delivery_capacity.service import HORIZON, Candidate, capacity_availability
from app.modules.delivery_pricing.service import resolve_fee
from app.modules.identity.address_models import CustomerAddress
from app.modules.identity.addresses import lock_address_owner, owned_address
from app.modules.orders.carts import (
    MAX_CART_LINES,
    CartChannel,
    EditRevision,
    cart_lines,
    cart_query,
    require_editable_cart,
)
from app.modules.orders.models import Cart, CartItem, CheckoutQuote, OrderItem
from app.modules.orders.packs import OrderedPack, pack_summary
from app.modules.platform.serviceability import ServingArea, serving_areas
from app.modules.taxation.commerce import (
    TaxAmounts,
    TaxSupply,
    delivery_tax,
    product_tax,
    resolve_supply,
)


class QuoteRequest(EditRevision):
    cart_id: UUID
    excluded_sku_ids: list[UUID] = Field(default_factory=list, max_length=MAX_CART_LINES)


class QuotedLine(BaseModel):
    combo_sku_id: UUID | None = None
    combo_name: str | None = None
    sku_id: UUID
    product_version_id: UUID
    label_version_id: UUID
    price_version_id: UUID
    name: str
    quantity: int
    unit_price_paise: int
    mrp_paise: int
    tax: TaxAmounts


class QuotedDelivery(BaseModel):
    rule_id: UUID
    revision: int
    fee_paise: int
    tax: TaxAmounts


class ComboSelection(BaseModel):
    sku_id: UUID
    product_version_id: UUID
    price_version_id: UUID
    quantity: int
    component_sku_ids: list[UUID]
    free_quantities: list[int]


class QuoteSnapshot(BaseModel):
    lines: list[QuotedLine]
    delivery: QuotedDelivery
    supply: TaxSupply
    combos: list[ComboSelection] = []

    def cart_skus(self) -> set[UUID]:
        # Bundle order lines represent components, but the basket holds the parent.
        return {line.combo_sku_id or line.sku_id for line in self.lines}

    def totals(self) -> dict[str, int]:
        amounts = [line.tax for line in self.lines] + [self.delivery.tax]
        return {
            "merchandise_paise": sum(line.unit_price_paise * line.quantity for line in self.lines),
            "delivery_fee_paise": self.delivery.fee_paise,
            "tax_paise": sum(amount.tax_paise for amount in amounts),
            "tax_added_paise": sum(amount.added_paise for amount in amounts),
            "payable_paise": sum(amount.gross_paise for amount in amounts),
        }


class QuoteView(BaseModel):
    packs: list[OrderedPack] = []
    model_config = ConfigDict(from_attributes=True)
    id: UUID
    cart_id: UUID
    cart_revision: int
    address_id: UUID
    address_revision: int
    store_id: UUID
    service_area_id: UUID
    capacity_policy_id: UUID
    window_start: datetime
    window_end: datetime
    merchandise_paise: int
    delivery_fee_paise: int
    tax_paise: int
    tax_added_paise: int
    payable_paise: int
    created_at: datetime
    expires_at: datetime
    lines: list[QuotedLine] = []
    delivery: QuotedDelivery | None = None
    payment_modes: list[str] = ["ONLINE"]


async def quote_coverage(db: AsyncSession, address: CustomerAddress, store_id: UUID) -> ServingArea:
    matches = await serving_areas(db, address.postal_code)
    selected = next((area for area in matches if area.store_id == store_id), None)
    if selected is None:
        raise CommandProblem(409, "ADDRESS_UNSERVICEABLE")
    return selected


async def quote_amounts(
    db: AsyncSession,
    address: CustomerAddress,
    area: ServingArea,
    lines: list[CartItem] | list[OrderItem],
    at: datetime,
    *,
    locked: bool = False,
) -> QuoteSnapshot:
    if not lines:
        raise CommandProblem(409, "CART_EMPTY")
    supply = await resolve_supply(db, area.store_id, address.postal_code, address.state, at)
    fee, reason = await resolve_fee(db, area.store_id, area.service_area_id, at)
    if fee is None:
        raise CommandProblem(409, reason or "DELIVERY_FEE_UNCONFIGURED")
    delivery = QuotedDelivery(
        rule_id=fee.rule_id,
        revision=fee.revision,
        fee_paise=fee.fee_paise,
        tax=await delivery_tax(db, fee, supply, at),
    )
    result = []
    combos = []
    demand: Counter[UUID] = Counter()
    for line in lines:
        offer = await checkout_offer(db, area.store_id, line.sku_id, at, locked=locked)
        if offer is None or offer.item.available < line.quantity:
            raise CommandProblem(409, "STOCK_UNAVAILABLE", str(line.sku_id))
        if offer.item.product_type in VIRTUAL_TYPES:
            parts = await checkout_bundle_parts(db, area.store_id, offer, at, locked=locked)
            if not parts:
                raise CommandProblem(409, "COMBO_COMPONENTS_OR_PRICE_UNAVAILABLE")
            combos.append(
                ComboSelection(
                    sku_id=line.sku_id,
                    product_version_id=offer.version.id,
                    price_version_id=offer.price_version_id,
                    quantity=line.quantity,
                    component_sku_ids=[part.sku_id for part in parts],
                    free_quantities=[part.free_quantity for part in parts],
                )
            )
            for part in parts:
                component = part.offer
                quantity = part.quantity * line.quantity
                demand[part.sku_id] += quantity
                classification = component.version.tax_classification_id
                reviewed_component_mode = offer.item.combo_tax_mode == "PER_COMPONENT_INCLUSIVE"
                same_product = (
                    offer.item.combo_tax_mode == "SAME_PRODUCT_INCLUSIVE"
                    and offer.item.product_type == "PROMOTIONAL_COMBO"
                    and len(parts) == 1
                    and 0 < part.free_quantity < part.quantity
                )
                if classification is None or (
                    not reviewed_component_mode
                    and classification != offer.version.tax_classification_id
                ):
                    raise CommandProblem(409, "COMBO_TAX_CONFIGURATION_REQUIRED")
                if component.item.available < demand[part.sku_id]:
                    raise CommandProblem(409, "STOCK_UNAVAILABLE", str(part.sku_id))
                tax = await product_tax(
                    db, classification, part.unit_price_paise * quantity, supply, at
                )
                if reviewed_component_mode or same_product:
                    if (
                        not tax.tax_inclusive
                        or tax.gross_paise > component.item.mrp_paise * quantity
                    ):
                        raise CommandProblem(409, "COMBO_TAX_CONFIGURATION_REQUIRED")
                elif tax.rate_basis_points or tax.cess_basis_points:
                    raise CommandProblem(409, "COMBO_TAX_CONFIGURATION_REQUIRED")
                result.append(
                    QuotedLine(
                        sku_id=part.sku_id,
                        combo_sku_id=line.sku_id,
                        combo_name=offer.item.name,
                        product_version_id=component.version.id,
                        label_version_id=component.version.label_version_id,
                        price_version_id=component.price_version_id,
                        name=component.item.name,
                        quantity=quantity,
                        unit_price_paise=part.unit_price_paise,
                        mrp_paise=component.item.mrp_paise,
                        tax=tax,
                    )
                )
            continue
        demand[line.sku_id] += line.quantity
        if offer.item.available < demand[line.sku_id]:
            raise CommandProblem(409, "STOCK_UNAVAILABLE", str(line.sku_id))
        classification = offer.version.tax_classification_id
        if classification is None:
            raise CommandProblem(409, "TAX_CONFIGURATION_REQUIRED", "PRODUCT_CLASSIFICATION")
        tax = await product_tax(
            db, classification, offer.item.price_paise * line.quantity, supply, at
        )
        if tax.gross_paise > offer.item.mrp_paise * line.quantity:
            raise CommandProblem(409, "PRICE_EXCEEDS_MRP", str(line.sku_id))
        result.append(
            QuotedLine(
                sku_id=line.sku_id,
                product_version_id=offer.version.id,
                label_version_id=offer.version.label_version_id,
                price_version_id=offer.price_version_id,
                name=offer.item.name,
                quantity=line.quantity,
                unit_price_paise=offer.item.price_paise,
                mrp_paise=offer.item.mrp_paise,
                tax=tax,
            )
        )
    return QuoteSnapshot(lines=result, delivery=delivery, supply=supply, combos=combos)


async def find_window(
    db: AsyncSession,
    area: ServingArea,
    at: datetime,
    deadline: datetime,
    item_units: int,
    quote: CheckoutQuote | None = None,
) -> Candidate:
    availability = await capacity_availability(db, area.store_id, area.timezone, at, at + HORIZON)
    for candidate in availability.windows:
        if quote and (candidate.policy.id, candidate.span.starts_at, candidate.span.ends_at) != (
            quote.capacity_policy_id,
            quote.window_start,
            quote.window_end,
        ):
            continue
        if candidate.span.ends_at > deadline and candidate.fits(1, item_units):
            return candidate
    raise CommandProblem(409, "CAPACITY_UNAVAILABLE")


async def owned_quote(
    db: AsyncSession, owner: UUID, quote_id: UUID, *, channel: CartChannel = "APP"
) -> CheckoutQuote:
    quote = await db.scalar(
        select(CheckoutQuote)
        .join(Cart, Cart.id == CheckoutQuote.cart_id)
        .where(
            CheckoutQuote.id == quote_id,
            CheckoutQuote.customer_id == owner,
            Cart.channel == channel,
        )
    )
    if quote is None:
        raise CommandProblem(404, "QUOTE_NOT_FOUND")
    return quote


def customer_cod_allowed(store_id: UUID, payable_paise: int) -> bool:
    return (
        settings.app_env in {"local", "test"}
        and settings.commerce_checkout_enabled
        and store_id in settings.customer_pay_at_door_store_ids
        and 0 < payable_paise <= settings.customer_pay_at_door_max_paise
    )


def quote_view(quote: CheckoutQuote, *, channel: CartChannel = "APP") -> QuoteView:
    snapshot = QuoteSnapshot.model_validate(quote.snapshot)
    result = QuoteView.model_validate(quote)
    result.lines = snapshot.lines
    result.packs = pack_summary(quote.snapshot)
    result.delivery = snapshot.delivery
    if channel == "APP" and customer_cod_allowed(quote.store_id, quote.payable_paise):
        result.payment_modes = ["ONLINE", "PAY_AT_DOOR"]
    return result


def hold_minutes(channel: CartChannel) -> int:
    return settings.assisted_hold_minutes if channel == "PHONE" else settings.checkout_hold_minutes


async def create_quote(
    db: AsyncSession,
    owner: UUID,
    key: UUID,
    body: QuoteRequest,
    *,
    channel: CartChannel = "APP",
) -> QuoteView:
    await lock_address_owner(db, owner)
    cart = await cart_query(db, owner, body.cart_id, lock=True, channel=channel)
    await require_editable_cart(db, cart, body.expected_revision)
    address = await owned_address(db, owner, cart.address_id, active=True)
    area = await quote_coverage(db, address, cart.store_id)
    now = datetime.now(UTC)
    lines = await cart_lines(db, cart.id)
    excluded = set(body.excluded_sku_ids)
    if excluded:
        if channel != "APP" or not excluded.issubset({row.sku_id for row in lines}):
            raise CommandProblem(409, "QUOTE_CART_CHANGED")
        for row in lines:
            if row.sku_id in excluded:
                offer = await checkout_offer(db, cart.store_id, row.sku_id, now)
                if offer and offer.item.available >= row.quantity:
                    raise CommandProblem(409, "QUOTE_CART_CHANGED")
        lines = [row for row in lines if row.sku_id not in excluded]
    snapshot = await quote_amounts(db, address, area, lines, now)
    deadline = now + timedelta(minutes=hold_minutes(channel))
    candidate = await find_window(
        db, area, now, deadline, sum(line.quantity for line in snapshot.lines)
    )
    quote = CheckoutQuote(
        customer_id=owner,
        cart_id=cart.id,
        cart_revision=cart.revision,
        address_id=address.id,
        address_revision=address.revision,
        store_id=cart.store_id,
        service_area_id=area.service_area_id,
        capacity_policy_id=candidate.policy.id,
        window_start=candidate.span.starts_at,
        window_end=candidate.span.ends_at,
        snapshot=snapshot.model_dump(mode="json"),
        created_at=now,
        expires_at=now + timedelta(minutes=settings.checkout_quote_minutes),
        **snapshot.totals(),
    )
    db.add(quote)
    await db.flush()
    record_event(
        db,
        action="commerce.quote.create",
        outcome="SUCCESS",
        target_type="checkout_quote",
        target_id=quote.id,
        actor_user_id=owner,
        store_id=cart.store_id,
        request_id=key,
    )
    return quote_view(quote, channel=channel)
