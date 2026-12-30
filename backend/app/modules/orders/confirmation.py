from collections import Counter
from datetime import datetime
from uuid import UUID

from sqlalchemy import func, select
from sqlalchemy.ext.asyncio import AsyncSession

from app.core.problems import CommandProblem
from app.modules.delivery_capacity.allocations import (
    commit_capacity,
    hold_capacity,
    live_capacity,
    locked_window,
)
from app.modules.fulfilment.picking import enqueue_pick_task
from app.modules.identity.addresses import owned_address
from app.modules.inventory.reservation_models import Reservation
from app.modules.inventory.reservations import (
    Demand,
    active_stock,
    establish_reservation,
    live_reservation,
    lock_reservation_skus,
)
from app.modules.orders.carts import cart_lines
from app.modules.orders.checkout import append_history
from app.modules.orders.lifecycle import _end_hold, _review_safety, _transition, order_items
from app.modules.orders.models import Cart, CheckoutQuote, Order
from app.modules.orders.quotes import (
    QuoteSnapshot,
    find_window,
    owned_quote,
    quote_amounts,
    quote_coverage,
)


async def confirm_capture(
    db: AsyncSession, order: Order, at: datetime, key: UUID, *, collection_by: UUID | None = None
) -> str:
    """Confirm against the locked order. Return an outcome for capture accounting."""
    if order.status == "PENDING_PAYMENT" and at >= order.reservation_deadline:
        await _end_hold(db, order, at, key, "PAYMENT_EXPIRED", "RESERVATION_EXPIRED")
    if order.status not in {"PENDING_PAYMENT", "PAYMENT_EXPIRED"}:
        return "ORDER_UNAVAILABLE"
    if order.status == "PENDING_PAYMENT":
        await _review_safety(db, order, at, key)
        if order.status != "PENDING_PAYMENT":
            return "RESERVATION_SHORTAGE"
    else:
        try:
            async with db.begin_nested():
                await _reacquire(db, order, at, key)
        except CommandProblem as error:
            await db.refresh(order)
            await _close_expired(db, order, at, key)
            return error.code

    reservation = await live_reservation(db, order.id)
    capacity = await live_capacity(db, order.id)
    if reservation is None or reservation.state != "ACTIVE" or capacity is None:
        raise CommandProblem(409, "RESERVATION_RECONCILIATION_REQUIRED")
    expected = {item.id: item.quantity for item in await order_items(db, order.id)}
    reserved: Counter[UUID] = Counter()
    for line, allocation in await active_stock(db, reservation.id):
        reserved[line.order_item_id] += allocation.remaining
    if reserved != expected or capacity[0].item_units != sum(expected.values()):
        raise CommandProblem(409, "RESERVATION_RECONCILIATION_REQUIRED")
    await commit_capacity(db, *capacity, key)
    reservation.state = "FIRM"
    previous = order.status
    order.status = "CONFIRMED"
    order.safety_blocked = False
    order.confirmed_at = at
    order.updated_at = at
    order.revision += 1
    reason = "PAY_AT_DOOR_AUTHORIZED" if collection_by else "PAYMENT_CAPTURED"
    append_history(db, order, previous, reason, key, collection_by)
    await enqueue_pick_task(db, order, expected)
    if order.channel == "APP":
        quote = await db.get(CheckoutQuote, order.quote_id)
        # A late capture must never clear a subsequently edited basket.
        cart = await db.scalar(
            select(Cart)
            .where(
                Cart.id == quote.cart_id,
                Cart.customer_id == order.customer_id,
                Cart.status == "ACTIVE",
                Cart.revision == quote.cart_revision + 1,
            )
            .with_for_update()
            .execution_options(populate_existing=True)
        )
        if cart is not None:
            selected = QuoteSnapshot.model_validate(quote.snapshot).cart_skus()
            rows = await cart_lines(db, cart.id)
            if any(row.sku_id not in selected for row in rows):
                for row in rows:
                    if row.sku_id in selected:
                        await db.delete(row)
            else:
                cart.status = "CHECKED_OUT"
            cart.revision += 1
            cart.updated_at = at
    await db.flush()
    return "CONFIRMED"


async def _reacquire(db: AsyncSession, order: Order, at: datetime, key: UUID) -> None:
    if at >= order.late_payment_until:
        raise CommandProblem(409, "LATE_PAYMENT_GRACE_ENDED")
    quote = await owned_quote(db, order.customer_id, order.quote_id, channel=order.channel)
    if QuoteSnapshot.model_validate(quote.snapshot).combos:
        raise CommandProblem(409, "LATE_COMBO_PAYMENT_REFUND_REQUIRED")
    address = await owned_address(db, order.customer_id, quote.address_id, active=True)
    if address.revision != quote.address_revision:
        raise CommandProblem(409, "QUOTE_ADDRESS_CHANGED")
    area = await quote_coverage(db, address, order.store_id)
    if area.service_area_id != quote.service_area_id:
        raise CommandProblem(409, "QUOTE_SERVICEABILITY_CHANGED")
    items = await order_items(db, order.id)
    units = sum(item.quantity for item in items)
    candidate = await find_window(db, area, at, order.late_payment_until, units)
    window = await locked_window(db, order.store_id, candidate, units)
    await hold_capacity(db, order.id, window, units, key, None)
    await lock_reservation_skus(db, (item.sku_id for item in items))
    current = await quote_amounts(db, address, area, items, at, locked=True)
    if current != QuoteSnapshot.model_validate(quote.snapshot):
        raise CommandProblem(409, "PRICE_CHANGED")
    generation = await db.scalar(
        select(func.max(Reservation.generation)).where(Reservation.order_id == order.id)
    )
    if generation is None:
        raise CommandProblem(409, "RESERVATION_RECONCILIATION_REQUIRED")
    await establish_reservation(
        db,
        order.id,
        order.store_id,
        [Demand(item.id, item.sku_id, item.product_version_id, item.quantity) for item in items],
        at,
        order.late_payment_until,
        key,
        None,
        window.starts_at,
        generation=generation + 1,
    )


async def _close_expired(db: AsyncSession, order: Order, at: datetime, key: UUID) -> None:
    for item in await order_items(db, order.id):
        item.cancelled_quantity = item.quantity - item.fulfilled_quantity
    _transition(db, order, "CANCELLED", at, key, "LATE_PAYMENT_UNFULFILLABLE")
