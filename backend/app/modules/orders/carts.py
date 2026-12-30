from datetime import UTC, datetime
from typing import Literal
from uuid import UUID

from pydantic import BaseModel, ConfigDict, Field
from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession

from app.core.problems import CommandProblem
from app.modules.audit.service import record_event
from app.modules.catalogue.cart_display import cart_identity
from app.modules.catalogue.publication import checkout_offer
from app.modules.identity.addresses import lock_address_owner, owned_address
from app.modules.orders.models import Cart, CartItem, CheckoutQuote, Order
from app.modules.platform.delivery_availability import select_delivery_store
from app.modules.platform.serviceability import serving_areas

MAX_CART_LINES = 50
CartChannel = Literal["APP", "PHONE"]


class Body(BaseModel):
    model_config = ConfigDict(extra="forbid")


class CartCreate(Body):
    address_id: UUID


class EditRevision(Body):
    expected_revision: int = Field(strict=True, ge=1, le=2**31 - 2)


class ChangeAddress(EditRevision):
    address_id: UUID


class SetQuantity(EditRevision):
    quantity: int = Field(strict=True, ge=1, le=99)


class AddItem(SetQuantity):
    sku_id: UUID


class CartReference(BaseModel):
    model_config = ConfigDict(from_attributes=True)
    id: UUID
    address_id: UUID
    store_id: UUID
    status: Literal["ACTIVE", "CHECKED_OUT"]
    revision: int
    created_at: datetime
    updated_at: datetime


class CartLineView(BaseModel):
    name: str | None = None
    category_id: UUID | None = None
    has_thumbnail: bool = False
    sku_id: UUID
    quantity: int
    advisory_price_paise: int
    current_price_paise: int | None
    available: int
    status: Literal["AVAILABLE", "PRICE_CHANGED", "UNAVAILABLE"]


class CartView(CartReference):
    items: list[CartLineView]
    pending_order_id: UUID | None = None


async def cart_query(
    db: AsyncSession,
    customer_id: UUID,
    cart_id: UUID | None = None,
    *,
    lock: bool = False,
    channel: CartChannel = "APP",
) -> Cart:
    stmt = select(Cart).where(Cart.customer_id == customer_id, Cart.channel == channel)
    stmt = stmt.where(Cart.id == cart_id) if cart_id else stmt.where(Cart.status == "ACTIVE")
    row = await db.scalar(stmt.with_for_update() if lock else stmt)
    if row is None:
        raise CommandProblem(404, "CART_NOT_FOUND")
    return row


async def cart_lines(db: AsyncSession, cart_id: UUID) -> list[CartItem]:
    return list(
        await db.scalars(
            select(CartItem).where(CartItem.cart_id == cart_id).order_by(CartItem.sku_id)
        )
    )


def require_cart_revision(cart: Cart, revision: int) -> None:
    if cart.status != "ACTIVE":
        raise CommandProblem(409, "CART_CHECKED_OUT")
    if cart.revision != revision:
        raise CommandProblem(409, "CART_REVISION_CONFLICT")


async def pending_cart_order(db: AsyncSession, cart: Cart) -> UUID | None:
    if cart.channel != "APP":
        return None
    return await db.scalar(
        select(Order.id)
        .join(CheckoutQuote, CheckoutQuote.id == Order.quote_id)
        .where(
            CheckoutQuote.cart_id == cart.id,
            Order.status.in_(("PENDING_PAYMENT", "PAYMENT_EXPIRED")),
        )
        .order_by(Order.created_at.desc())
        .limit(1)
    )


async def require_editable_cart(db: AsyncSession, cart: Cart, revision: int) -> None:
    require_cart_revision(cart, revision)
    if await pending_cart_order(db, cart):
        raise CommandProblem(409, "CART_PAYMENT_PENDING")


async def display_cart(db: AsyncSession, cart: Cart, at: datetime) -> CartView:
    rows = []
    for line in await cart_lines(db, cart.id):
        offer = await checkout_offer(db, cart.store_id, line.sku_id, at)
        price = offer.item.price_paise if offer else None
        available = offer.item.available if offer else 0
        status = (
            "UNAVAILABLE"
            if available < line.quantity
            else "PRICE_CHANGED"
            if price != line.advisory_price_paise
            else "AVAILABLE"
        )
        display = {}
        if status == "UNAVAILABLE":
            display = await cart_identity(db, cart.store_id, line.sku_id, line.display_snapshot)
        rows.append(
            CartLineView(
                name=display.get("name"),
                category_id=display.get("category_id"),
                has_thumbnail=bool(display.get("media_id")),
                sku_id=line.sku_id,
                quantity=line.quantity,
                advisory_price_paise=line.advisory_price_paise,
                current_price_paise=price,
                available=available,
                status=status,
            )
        )
    return CartView(
        **CartReference.model_validate(cart).model_dump(),
        items=rows,
        pending_order_id=await pending_cart_order(db, cart),
    )


async def _store_for_address(
    db: AsyncSession, owner_id: UUID, address_id: UUID, at: datetime
) -> UUID:
    address = await owned_address(db, owner_id, address_id, active=True)
    selected = (await select_delivery_store(db, address.postal_code, at)).service.store_id
    if selected is None:
        raise CommandProblem(409, "ADDRESS_UNSERVICEABLE")
    return selected


async def create_cart(
    db: AsyncSession,
    owner: UUID,
    body: CartCreate,
    key: UUID,
    *,
    assisted_store: UUID | None = None,
) -> CartReference:
    await lock_address_owner(db, owner)
    now = datetime.now(UTC)
    if assisted_store is None:
        if await db.scalar(
            select(Cart.id).where(
                Cart.customer_id == owner, Cart.status == "ACTIVE", Cart.channel == "APP"
            )
        ):
            raise CommandProblem(409, "ACTIVE_CART_EXISTS")
        store_id = await _store_for_address(db, owner, body.address_id, now)
        channel = "APP"
    else:
        address = await owned_address(db, owner, body.address_id, active=True)
        areas = await serving_areas(db, address.postal_code)
        if not any(area.store_id == assisted_store for area in areas):
            raise CommandProblem(409, "ADDRESS_UNSERVICEABLE")
        store_id, channel = assisted_store, "PHONE"
    cart = Cart(customer_id=owner, store_id=store_id, address_id=body.address_id, channel=channel)
    db.add(cart)
    await db.flush()
    _cart_event(db, cart, key, "create")
    return CartReference.model_validate(cart)


async def change_address(
    db: AsyncSession,
    owner: UUID,
    cart_id: UUID,
    body: ChangeAddress,
    key: UUID,
) -> CartReference:
    await lock_address_owner(db, owner)
    cart = await cart_query(db, owner, cart_id, lock=True)
    await require_editable_cart(db, cart, body.expected_revision)
    now = datetime.now(UTC)
    target = await _store_for_address(db, owner, body.address_id, now)
    if target != cart.store_id:
        unavailable = []
        for line in await cart_lines(db, cart.id):
            offer = await checkout_offer(db, target, line.sku_id, now)
            if offer is None or offer.item.available < line.quantity:
                unavailable.append(str(line.sku_id))
        if unavailable:
            raise CommandProblem(409, "CART_ITEMS_UNAVAILABLE_AT_STORE", *unavailable)
    cart.address_id = body.address_id
    cart.store_id = target
    return await _edited(db, cart, now, key, "address")


async def change_line(
    db: AsyncSession,
    owner: UUID,
    cart_id: UUID,
    sku_id: UUID,
    action: Literal["add", "update", "remove"],
    body: SetQuantity | EditRevision,
    key: UUID,
    *,
    channel: CartChannel = "APP",
) -> CartReference:
    cart = await cart_query(db, owner, cart_id, lock=True, channel=channel)
    await require_editable_cart(db, cart, body.expected_revision)
    row = await db.get(CartItem, (cart_id, sku_id))
    if action == "add" and row:
        raise CommandProblem(409, "CART_SKU_ALREADY_EXISTS")
    if action != "add" and row is None:
        raise CommandProblem(404, "CART_ITEM_NOT_FOUND")
    now = datetime.now(UTC)
    if action == "remove":
        await db.delete(row)
    else:
        quantity = body.quantity
        offer = await checkout_offer(db, cart.store_id, sku_id, now)
        if offer is None or offer.item.available < quantity:
            raise CommandProblem(409, "STOCK_UNAVAILABLE", str(sku_id))
        if row is None:
            if len(await cart_lines(db, cart.id)) >= MAX_CART_LINES:
                raise CommandProblem(422, "CART_LINE_LIMIT")
            row = CartItem(cart_id=cart_id, sku_id=sku_id)
            db.add(row)
        row.quantity = quantity
        row.advisory_price_paise = offer.item.price_paise
        if cart.channel == "APP":
            row.display_snapshot = await cart_identity(db, cart.store_id, sku_id, None)
    return await _edited(db, cart, now, key, action)


async def _edited(
    db: AsyncSession,
    cart: Cart,
    now: datetime,
    key: UUID,
    action: str,
) -> CartReference:
    cart.revision += 1
    cart.updated_at = now
    await db.flush()
    _cart_event(db, cart, key, action)
    return CartReference.model_validate(cart)


def _cart_event(db: AsyncSession, cart: Cart, key: UUID, action: str):
    record_event(
        db,
        action=f"commerce.cart.{action}",
        outcome="SUCCESS",
        target_type="cart",
        target_id=cart.id,
        actor_user_id=cart.customer_id,
        store_id=cart.store_id,
        request_id=key,
        facts={"revision": str(cart.revision)},
    )
