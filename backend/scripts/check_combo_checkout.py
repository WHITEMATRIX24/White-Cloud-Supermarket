"""Local rollback-only integration check for component-backed combo checkout."""

import asyncio
from datetime import UTC, datetime, timedelta
from uuid import uuid4

from sqlalchemy import select

import app.main  # noqa: F401 - initialize application models before standalone checks
from app.core.config import settings
from app.db.session import SessionFactory
from app.modules.catalogue.models import Sku
from app.modules.catalogue.publication import checkout_offer
from app.modules.fulfilment.models import PickTask
from app.modules.fulfilment.picking import work_view
from app.modules.identity.address_models import CustomerAddress
from app.modules.inventory.reservations import active_stock, live_reservation
from app.modules.orders import carts, quotes
from app.modules.orders.checkout import PlaceOrder, place_order
from app.modules.orders.confirmation import confirm_capture
from app.modules.orders.lifecycle import cancel_order
from app.modules.orders.models import Cart, Order


async def check(code, expected_price, expected_units):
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
            assert addr, "No free local test address"
            owner = addr.customer_id
            cart = await carts.create_cart(db, owner, carts.CartCreate(address_id=addr.id), uuid4())
            sku = await db.scalar(select(Sku.id).where(Sku.sku_code == code))
            offer = await checkout_offer(db, cart.store_id, sku, datetime.now(UTC))
            assert offer and offer.item.available
            cart = await carts.change_line(
                db,
                owner,
                cart.id,
                sku,
                "add",
                carts.SetQuantity(expected_revision=cart.revision, quantity=1),
                uuid4(),
            )
            quote = await quotes.create_quote(
                db,
                owner,
                uuid4(),
                quotes.QuoteRequest(cart_id=cart.id, expected_revision=cart.revision),
            )
            assert quote.merchandise_paise == expected_price, quote
            assert sum(line.quantity for line in quote.lines) == expected_units
            assert all(line.sku_id != sku for line in quote.lines)
            placed = await place_order(
                db,
                owner,
                uuid4(),
                PlaceOrder(quote_id=quote.id, expected_revision=quote.cart_revision),
            )
            reservation = await live_reservation(db, placed.id)
            assert reservation
            allocations = await active_stock(db, reservation.id)
            assert sum(a.remaining for _, a in allocations) == expected_units
            assert all(line.sku_id != sku for line, _ in allocations)
            await cancel_order(
                db, owner, placed.id, carts.EditRevision(expected_revision=placed.revision), uuid4()
            )
            assert await live_reservation(db, placed.id) is None
            after = await checkout_offer(db, cart.store_id, sku, datetime.now(UTC))
            assert after.item.available == offer.item.available
            print(
                f"PASS: {code}: priced {expected_price}, reserved {expected_units} "
                "components, cancelled and restored"
            )
            current = await carts.cart_query(db, owner)
            sku_component = quote.lines[0].sku_id
            changed = await carts.change_line(
                db,
                owner,
                current.id,
                sku_component,
                "add",
                carts.SetQuantity(expected_revision=current.revision, quantity=1),
                uuid4(),
            )
            overlap = await quotes.create_quote(
                db,
                owner,
                uuid4(),
                quotes.QuoteRequest(cart_id=cart.id, expected_revision=changed.revision),
            )
            assert sum(line.quantity for line in overlap.lines) == expected_units + 1
            same = [line for line in overlap.lines if line.sku_id == sku_component]
            assert len(same) == 2 and {line.combo_sku_id for line in same} == {None, sku}
            placed_overlap = await place_order(
                db,
                owner,
                uuid4(),
                PlaceOrder(quote_id=overlap.id, expected_revision=overlap.cart_revision),
            )
            reservation = await live_reservation(db, placed_overlap.id)
            allocations = await active_stock(db, reservation.id)
            assert sum(a.remaining for _, a in allocations) == expected_units + 1
            await cancel_order(
                db,
                owner,
                placed_overlap.id,
                carts.EditRevision(expected_revision=placed_overlap.revision),
                uuid4(),
            )
            changed = await carts.cart_query(db, owner)
            print(f"PASS: {code}: standalone and combo component reserve together")
            changed = await carts.change_line(
                db,
                owner,
                cart.id,
                sku_component,
                "remove",
                carts.EditRevision(expected_revision=changed.revision),
                uuid4(),
            )
            quote = await quotes.create_quote(
                db,
                owner,
                uuid4(),
                quotes.QuoteRequest(cart_id=cart.id, expected_revision=changed.revision),
            )
            placed = await place_order(
                db,
                owner,
                uuid4(),
                PlaceOrder(quote_id=quote.id, expected_revision=quote.cart_revision),
            )
            order = await db.get(Order, placed.id)
            async with db.begin_nested() as savepoint:
                outcome = await confirm_capture(
                    db, order, order.reservation_deadline + timedelta(seconds=1), uuid4()
                )
                assert outcome == "LATE_COMBO_PAYMENT_REFUND_REQUIRED", outcome
                assert order.status == "CANCELLED"
                assert await live_reservation(db, order.id) is None
                print(f"PASS: {code}: late capture rejected, stock released")
                await savepoint.rollback()
            await db.refresh(order)
            outcome = await confirm_capture(db, order, datetime.now(UTC), uuid4())
            assert outcome == "CONFIRMED", outcome
            reservation = await live_reservation(db, order.id)
            assert reservation and reservation.state == "FIRM"
            pick = await db.scalar(select(PickTask).where(PickTask.order_id == order.id))
            work = await work_view(db, pick)
            assert work.allocations and all(a.combo_name for a in work.allocations)
            print(
                f"PASS: {code}: confirmation creates firm reservations and named groups for picker"
            )

            from app.modules.fulfilment import packing, picking
            from app.modules.identity.authorization import (
                ActorContext,
                PermissionCode,
                has_permission,
            )

            candidates = await db.scalars(
                select(PickTask.picker_id)
                .where(PickTask.store_id == cart.store_id, PickTask.picker_id.is_not(None))
                .distinct()
            )
            picker = None
            for candidate in candidates:
                if await has_permission(
                    db, ActorContext(candidate), PermissionCode.PICK_PACK, store_id=cart.store_id
                ):
                    picker = candidate
                    break
            assert picker, "No eligible demo picker"
            args = (db, cart.store_id, pick.id)
            await picking.assign(*args, picker, None, uuid4())
            scans = []
            for a in work.allocations:
                scans.append(
                    await picking.record_pick(
                        *args,
                        picker,
                        uuid4(),
                        picking.PickInput(
                            expected_revision=order.revision,
                            scan_ref=uuid4(),
                            allocation_id=a.id,
                            sku_id=a.sku_id,
                            lot_id=a.lot_id,
                            bin_id=a.bin_id,
                            quantity=a.remaining,
                        ),
                    )
                )
            bag = await packing.create_bag(*args, picker, uuid4(), packing.BagCreate())
            for scan in scans:
                await packing.add_to_bag(
                    *args,
                    bag.id,
                    picker,
                    uuid4(),
                    packing.BagPut(pick_scan_id=scan.id, quantity=scan.quantity),
                )
            await packing.seal_bag(
                *args, bag.id, picker, uuid4(), packing.BagLabel(label_code=bag.label_code)
            )
            await packing.finish_packing(
                *args, picker, uuid4(), carts.EditRevision(expected_revision=order.revision)
            )
            assert order.status == "PACKED", order.status
            print(f"PASS: {code} picked, bagged, sealed and packed")
        finally:
            await db.rollback()


async def main():
    assert settings.app_env == "local"
    await check("DEMO-COMBO-3", 19900, 3)
    await check("DEMO-COMBO-4", 9000, 3)


if __name__ == "__main__":
    asyncio.run(main())
