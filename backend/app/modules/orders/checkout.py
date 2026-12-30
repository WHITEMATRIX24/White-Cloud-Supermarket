from datetime import UTC, datetime, timedelta
from typing import Literal
from uuid import UUID, uuid4

from pydantic import BaseModel, ConfigDict
from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession

from app.core.config import settings
from app.core.problems import CommandProblem
from app.modules.audit.service import record_event
from app.modules.delivery_capacity.allocations import hold_capacity, locked_window
from app.modules.identity.addresses import AddressView, lock_address_owner, owned_address
from app.modules.inventory.reservations import Demand, establish_reservation, lock_reservation_skus
from app.modules.notifications.events import ORDER_EVENTS, delivered_notice, enqueue
from app.modules.orders.carts import (
    CartChannel,
    EditRevision,
    cart_lines,
    cart_query,
    require_editable_cart,
)
from app.modules.orders.models import Order, OrderHistory, OrderItem, OrderState
from app.modules.orders.quotes import (
    QuoteSnapshot,
    customer_cod_allowed,
    find_window,
    hold_minutes,
    owned_quote,
    quote_amounts,
    quote_coverage,
)
from app.modules.platform.stores import lock_operating_store


class PlaceOrder(EditRevision):
    quote_id: UUID
    payment_mode: Literal["ONLINE", "PAY_AT_DOOR"] = "ONLINE"


class OrderRef(BaseModel):
    model_config = ConfigDict(from_attributes=True)
    id: UUID
    public_ref: str
    status: OrderState
    revision: int
    reservation_deadline: datetime


def require_checkout_enabled() -> None:
    if not settings.commerce_checkout_enabled or settings.app_env not in {"local", "test"}:
        raise CommandProblem(403, "CHECKOUT_DISABLED")


def append_history(
    db: AsyncSession,
    order: Order,
    previous: str | None,
    reason: str,
    key: UUID,
    actor: UUID | None,
) -> None:
    db.add(
        OrderHistory(
            order_id=order.id,
            revision=order.revision,
            from_status=previous,
            to_status=order.status,
            reason=reason,
            actor_id=actor,
            request_id=key,
        )
    )
    record_event(
        db,
        action="commerce.order.transition",
        outcome="SUCCESS",
        target_type="order",
        target_id=order.id,
        actor_user_id=actor,
        store_id=order.store_id,
        request_id=key,
        facts={"previous": previous or "", "state": order.status, "reason": reason},
    )
    if order.status == "DELIVERED" and previous != order.status:
        delivered_notice(
            db,
            user=order.customer_id,
            store=order.store_id,
            order=order.id,
            version=order.revision,
            reference=order.public_ref,
        )
    event_type = ORDER_EVENTS.get(order.status)
    if event_type and previous != order.status:
        enqueue(
            db,
            aggregate_type="order",
            aggregate_id=order.id,
            version=order.revision,
            event_type=event_type,
            customer=order.customer_id,
            store=order.store_id,
            public_ref=order.public_ref,
        )


async def place_order(
    db: AsyncSession,
    owner: UUID,
    key: UUID,
    body: PlaceOrder,
    *,
    channel: CartChannel = "APP",
    staff_id: UUID | None = None,
) -> OrderRef:
    require_checkout_enabled()
    await lock_address_owner(db, owner)
    quote = await owned_quote(db, owner, body.quote_id, channel=channel)
    if await db.scalar(select(Order.id).where(Order.quote_id == quote.id)):
        raise CommandProblem(409, "QUOTE_ALREADY_ACCEPTED")
    cart = await cart_query(db, owner, quote.cart_id, lock=True, channel=channel)
    await require_editable_cart(db, cart, body.expected_revision)
    at_door = channel == "APP" and body.payment_mode == "PAY_AT_DOOR"
    if at_door and not customer_cod_allowed(quote.store_id, quote.payable_paise):
        raise CommandProblem(403, "PAY_AT_DOOR_DISABLED")
    if (cart.revision, cart.address_id, cart.store_id) != (
        quote.cart_revision,
        quote.address_id,
        quote.store_id,
    ):
        raise CommandProblem(409, "QUOTE_CART_CHANGED")
    address = await owned_address(db, owner, cart.address_id)
    if address.archived_at or address.revision != quote.address_revision:
        raise CommandProblem(409, "QUOTE_ADDRESS_CHANGED")
    await lock_operating_store(db, quote.store_id)
    now = datetime.now(UTC)
    if quote.expires_at <= now:
        raise CommandProblem(409, "QUOTE_EXPIRED")
    area = await quote_coverage(db, address, cart.store_id)
    if area.service_area_id != quote.service_area_id:
        raise CommandProblem(409, "QUOTE_SERVICEABILITY_CHANGED")
    deadline = now + timedelta(minutes=hold_minutes(channel))
    accepted = QuoteSnapshot.model_validate(quote.snapshot)
    order_id = uuid4()
    order = Order(
        id=order_id,
        public_ref=f"WC-{order_id.hex.upper()}",
        customer_id=owner,
        channel=channel,
        store_id=quote.store_id,
        service_area_id=quote.service_area_id,
        quote_id=quote.id,
        address_snapshot=AddressView.model_validate(address).model_dump(mode="json"),
        delivery_tax_snapshot={
            "delivery": accepted.delivery.model_dump(mode="json"),
            "supply": accepted.supply.model_dump(mode="json"),
            "calculation_version": 2,
        },
        window_start=quote.window_start,
        window_end=quote.window_end,
        reservation_deadline=deadline,
        late_payment_until=deadline
        + timedelta(minutes=settings.checkout_late_payment_grace_minutes),
        created_at=now,
        updated_at=now,
        **accepted.totals(),
    )
    db.add(order)
    await db.flush()
    units = sum(line.quantity for line in accepted.lines)
    candidate = await find_window(db, area, now, deadline, units, quote)
    window = await locked_window(db, quote.store_id, candidate, units)
    await hold_capacity(db, order.id, window, units, key, staff_id or owner)
    await lock_reservation_skus(
        db, [line.sku_id for line in accepted.lines] + [combo.sku_id for combo in accepted.combos]
    )
    rechecked_at = datetime.now(UTC)
    if rechecked_at >= quote.expires_at:
        raise CommandProblem(409, "QUOTE_EXPIRED")
    if rechecked_at >= deadline:
        raise CommandProblem(409, "RESERVATION_EXPIRED")
    selected = accepted.cart_skus()
    current = await quote_amounts(
        db,
        address,
        area,
        [row for row in await cart_lines(db, cart.id) if row.sku_id in selected],
        rechecked_at,
        locked=True,
    )
    if [(line.sku_id, line.quantity) for line in current.lines] != [
        (line.sku_id, line.quantity) for line in accepted.lines
    ]:
        raise CommandProblem(409, "QUOTE_CART_CHANGED")
    for previous, refreshed in zip(accepted.lines, current.lines, strict=True):
        if (previous.product_version_id, previous.label_version_id, previous.mrp_paise) != (
            refreshed.product_version_id,
            refreshed.label_version_id,
            refreshed.mrp_paise,
        ):
            raise CommandProblem(409, "QUOTE_PRODUCT_CHANGED", str(previous.sku_id))
    if current != accepted:
        raise CommandProblem(409, "PRICE_CHANGED")
    items = []
    for quoted in accepted.lines:
        item = OrderItem(
            id=uuid4(),
            order_id=order.id,
            store_id=order.store_id,
            sku_id=quoted.sku_id,
            product_version_id=quoted.product_version_id,
            label_version_id=quoted.label_version_id,
            price_version_id=quoted.price_version_id,
            name=quoted.name,
            combo_sku_id=quoted.combo_sku_id,
            combo_name=quoted.combo_name,
            quantity=quoted.quantity,
            unit_price_paise=quoted.unit_price_paise,
            mrp_paise=quoted.mrp_paise,
            gross_paise=quoted.tax.gross_paise,
            tax_snapshot=quoted.tax.model_dump(mode="json"),
        )
        db.add(item)
        items.append(Demand(item.id, item.sku_id, item.product_version_id, item.quantity))
    await db.flush()
    await establish_reservation(
        db, order.id, order.store_id, items, now, deadline, key, staff_id or owner, window.starts_at
    )
    if channel == "PHONE":
        cart.status = "CHECKED_OUT"
    cart.revision += 1
    cart.updated_at = now
    append_history(db, order, None, "ORDER_PLACED", key, staff_id or owner)
    await db.flush()
    if at_door:
        # The same atomic confirmation, stock and capacity workflow as assisted ordering.
        from app.modules.assisted_orders.models import DoorCollection
        from app.modules.delivery_capacity.allocations import assigned_window
        from app.modules.orders.confirmation import confirm_capture

        outcome = await confirm_capture(db, order, datetime.now(UTC), key, collection_by=owner)
        if outcome != "CONFIRMED":
            raise CommandProblem(409, outcome)
        assigned = await assigned_window(db, order.id)
        if assigned is None:
            raise CommandProblem(409, "CAPACITY_RECONCILIATION_REQUIRED")
        db.add(
            DoorCollection(
                order_id=order.id,
                authorized_by=owner,
                amount_paise=order.payable_paise,
                authorized_at=datetime.now(UTC),
                due_at=assigned.ends_at,
            )
        )
        await db.flush()
    return OrderRef.model_validate(order)
