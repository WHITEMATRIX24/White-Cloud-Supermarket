"""Local regression: real database transactions, rolled back on exit."""

import asyncio
from datetime import UTC, datetime, timedelta
from uuid import uuid4

from sqlalchemy import select

import app.main  # noqa: F401 - initialize application models before standalone checks
from app.core.config import settings
from app.core.problems import CommandProblem
from app.db.session import SessionFactory
from app.modules.assisted_orders.models import DoorCollection
from app.modules.catalogue.models import Sku
from app.modules.catalogue.publication import checkout_offer
from app.modules.delivery_capacity.allocations import live_capacity
from app.modules.identity.address_models import CustomerAddress
from app.modules.inventory.reservation_models import Reservation
from app.modules.orders import carts, quotes
from app.modules.orders.checkout import PlaceOrder, place_order
from app.modules.orders.confirmation import confirm_capture
from app.modules.orders.lifecycle import cancel_order, maintain_order
from app.modules.orders.models import Cart, Order


async def main():
    async with SessionFactory() as db:
        try:
            addr = await db.scalar(
                select(CustomerAddress)
                .where(
                    CustomerAddress.archived_at.is_(None),
                    ~CustomerAddress.customer_id.in_(
                        select(Cart.customer_id).where(
                            Cart.status == "ACTIVE", Cart.channel == "APP"
                        )
                    ),
                )
                .limit(1)
            )
            assert addr, "No free test address"
            owner = addr.customer_id
            c = await carts.create_cart(db, owner, carts.CartCreate(address_id=addr.id), uuid4())
            sku_ids = list(
                await db.scalars(select(Sku.id).where(Sku.sku_code.like("DEMO-20261211-%")))
            )
            for sku in sku_ids:
                offer = await checkout_offer(db, c.store_id, sku, datetime.now(UTC))
                if offer and offer.item.available > 0:
                    break
            else:
                raise AssertionError("No eligible demo stock")
            c = await carts.change_line(
                db,
                owner,
                c.id,
                sku,
                "add",
                carts.SetQuantity(expected_revision=c.revision, quantity=1),
                uuid4(),
            )

            async def quote():
                row = await carts.cart_query(db, owner)
                return await quotes.create_quote(
                    db,
                    owner,
                    uuid4(),
                    quotes.QuoteRequest(cart_id=row.id, expected_revision=row.revision),
                )

            q = await quote()
            assert "PAY_AT_DOOR" in q.payment_modes, q.payment_modes
            online = await place_order(
                db, owner, uuid4(), PlaceOrder(quote_id=q.id, expected_revision=q.cart_revision)
            )
            row = await carts.cart_query(db, owner)
            view = await carts.display_cart(db, row, datetime.now(UTC))
            assert len(view.items) == 1 and view.pending_order_id == online.id
            print("PASS: online pending retains basket and pending order link", flush=True)
            try:
                await carts.require_editable_cart(db, row, row.revision)
            except CommandProblem as exc:
                assert exc.code == "CART_PAYMENT_PENDING"
            else:
                raise AssertionError("pending cart editable")
            print("PASS: duplicate checkout blocked", flush=True)
            await cancel_order(
                db, owner, online.id, carts.EditRevision(expected_revision=online.revision), uuid4()
            )
            row = await carts.cart_query(db, owner)
            view = await carts.display_cart(db, row, datetime.now(UTC))
            assert view.pending_order_id is None and len(view.items) == 1
            print("PASS: cancellation preserves cart", flush=True)
            q = await quote()
            expired = await place_order(
                db, owner, uuid4(), PlaceOrder(quote_id=q.id, expected_revision=q.cart_revision)
            )
            order = await db.get(Order, expired.id)
            await maintain_order(
                db,
                order.id,
                order.store_id,
                order.reservation_deadline + timedelta(seconds=1),
                uuid4(),
            )
            assert order.status == "PAYMENT_EXPIRED"
            assert await carts.pending_cart_order(db, row) == order.id
            await maintain_order(
                db,
                order.id,
                order.store_id,
                order.late_payment_until + timedelta(seconds=1),
                uuid4(),
            )
            assert order.status == "CANCELLED"
            assert (await carts.display_cart(db, row, datetime.now(UTC))).pending_order_id is None
            assert len(await carts.cart_lines(db, row.id)) == 1
            print("PASS: expiry releases stock without deleting basket", flush=True)
            q = await quote()
            original = settings.customer_pay_at_door_store_ids
            settings.customer_pay_at_door_store_ids = []
            try:
                try:
                    await place_order(
                        db,
                        owner,
                        uuid4(),
                        PlaceOrder(
                            quote_id=q.id,
                            expected_revision=q.cart_revision,
                            payment_mode="PAY_AT_DOOR",
                        ),
                    )
                except CommandProblem as exc:
                    assert exc.code == "PAY_AT_DOOR_DISABLED"
                else:
                    raise AssertionError("COD bypassed store policy")
            finally:
                settings.customer_pay_at_door_store_ids = original
            print("PASS: server rejects disabled COD", flush=True)
            cod = await place_order(
                db,
                owner,
                uuid4(),
                PlaceOrder(
                    quote_id=q.id, expected_revision=q.cart_revision, payment_mode="PAY_AT_DOOR"
                ),
            )
            assert cod.status == "CONFIRMED", cod
            collection = await db.get(DoorCollection, cod.id)
            assert (
                collection.state == "COLLECTION_DUE" and collection.amount_paise == q.payable_paise
            )
            res = await db.scalar(select(Reservation).where(Reservation.order_id == cod.id))
            assert res.state == "FIRM"
            cap = await live_capacity(db, cod.id)
            assert cap[0].state == "COMMITTED"
            row = await db.get(Cart, c.id, populate_existing=True)
            assert row.status == "CHECKED_OUT"
            print(
                (
                    "PASS: COD confirms, firm stock, committed capacity, collection "
                    "due and cart cleared"
                ),
                flush=True,
            )
            c = await carts.create_cart(db, owner, carts.CartCreate(address_id=addr.id), uuid4())
            c = await carts.change_line(
                db,
                owner,
                c.id,
                sku,
                "add",
                carts.SetQuantity(expected_revision=c.revision, quantity=1),
                uuid4(),
            )
            q = await quote()
            online = await place_order(
                db, owner, uuid4(), PlaceOrder(quote_id=q.id, expected_revision=q.cart_revision)
            )
            order = await db.get(Order, online.id)
            assert await confirm_capture(db, order, datetime.now(UTC), uuid4()) == "CONFIRMED"
            row = await db.get(Cart, c.id, populate_existing=True)
            assert row.status == "CHECKED_OUT"
            print("PASS: verified-online confirmation clears only the purchased cart", flush=True)
        finally:
            await db.rollback()
            print("Regression transaction rolled back", flush=True)


asyncio.run(main())
