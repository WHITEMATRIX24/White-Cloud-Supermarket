"""Rollback-only recovery regression for the local delayed Pomegranate order."""

import asyncio
from datetime import UTC, datetime, timedelta
from unittest.mock import patch
from uuid import UUID, uuid4

from sqlalchemy import select

import app.main  # noqa: F401 - initialize application models before standalone checks
from app.core.problems import CommandProblem
from app.db.session import SessionFactory
from app.modules.assisted_orders.models import DoorCollection
from app.modules.catalogue.models import Sku
from app.modules.catalogue.publication import checkout_offer
from app.modules.delivery_capacity.allocations import capacity_mismatches, live_capacity
from app.modules.fulfilment import picking, recovery
from app.modules.fulfilment.models import PickTask
from app.modules.identity.address_models import CustomerAddress
from app.modules.notifications.models import OutboxEvent
from app.modules.orders import carts, quotes
from app.modules.orders.carts import EditRevision
from app.modules.orders.checkout import PlaceOrder, place_order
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
            assert addr, "No unused test address"
            owner = addr.customer_id
            c = await carts.create_cart(db, owner, carts.CartCreate(address_id=addr.id), uuid4())
            for sku in await db.scalars(select(Sku.id).where(Sku.sku_code.like("DEMO-20261211-%"))):
                offer = await checkout_offer(db, c.store_id, sku, datetime.now(UTC))
                if offer and offer.item.available > 0:
                    break
            else:
                raise AssertionError("No demo stock")
            c = await carts.change_line(
                db,
                owner,
                c.id,
                sku,
                "add",
                carts.SetQuantity(expected_revision=c.revision, quantity=1),
                uuid4(),
            )
            q = await quotes.create_quote(
                db, owner, uuid4(), quotes.QuoteRequest(cart_id=c.id, expected_revision=c.revision)
            )
            result = await place_order(
                db,
                owner,
                uuid4(),
                PlaceOrder(
                    quote_id=q.id, expected_revision=q.cart_revision, payment_mode="PAY_AT_DOOR"
                ),
            )
            o = await db.get(Order, result.id)
            t = await db.scalar(select(PickTask).where(PickTask.order_id == o.id))
            actor = UUID("79120796-0d1a-4d79-b1c5-479cf53e79b1")
            t, o = await picking.locked_task(db, o.store_id, t.id)
            _, original_window = await live_capacity(db, o.id)
            simulated = original_window.ends_at + timedelta(seconds=1)

            class Clock(datetime):
                @classmethod
                def now(cls, tz=None):
                    return simulated

            with patch.object(recovery, "datetime", Clock):
                view = await recovery.recovery_view(db, t, o, include_slots=True)
                print("Initial reasons:", view.reasons, "slots:", len(view.available_slots))
                assert "DELIVERY_WINDOW_EXPIRED" in view.reasons and view.can_reschedule
                before = await capacity_mismatches(db, o.store_id)
                old, window = await live_capacity(db, o.id)
                original = o.window_start
                due = await db.get(DoorCollection, o.id)
                original_due = due.due_at
                body = recovery.RescheduleInput(
                    expected_revision=o.revision,
                    starts_at=view.available_slots[0].starts_at,
                    customer_agreed=False,
                    reason="Local regression",
                )
                try:
                    await recovery.reschedule(db, o.store_id, t.id, actor, uuid4(), body)
                except CommandProblem as e:
                    assert e.code == "CUSTOMER_AGREEMENT_REQUIRED"
                else:
                    raise AssertionError("Missing consent gate")
                print("PASS: customer agreement required")
                try:
                    await recovery.revalidate(
                        db,
                        o.store_id,
                        t.id,
                        actor,
                        uuid4(),
                        EditRevision(expected_revision=o.revision),
                    )
                except CommandProblem as e:
                    assert e.code == "DELIVERY_WINDOW_EXPIRED"
                else:
                    raise AssertionError("Expired order cleared")
                print("PASS: expired slot cannot be cleared by revalidation")
                result = await recovery.reschedule(
                    db,
                    o.store_id,
                    t.id,
                    actor,
                    uuid4(),
                    body.model_copy(update={"customer_agreed": True}),
                )
                cap, new = await live_capacity(db, o.id)
                assert (
                    result.status == "CONFIRMED"
                    and not o.safety_blocked
                    and cap.state == "COMMITTED"
                    and old.state == "RELEASED"
                )
                assert (
                    new.starts_at == body.starts_at
                    and o.window_start == original
                    and due.due_at == original_due
                )
                assert await capacity_mismatches(db, o.store_id) == before
                assert await db.scalar(
                    select(OutboxEvent).where(
                        OutboxEvent.aggregate_id == o.id,
                        OutboxEvent.event_type == "DELIVERY_RESCHEDULED",
                        OutboxEvent.version == o.revision,
                    )
                )
                print(
                    "PASS: capacity transferred, original snapshots preserved, "
                    "customer notice queued"
                )
                work = await picking.work_view(db, t)
                assert not work.safety_blocked and not work.blocking_reasons
                await recovery.revalidate(
                    db, o.store_id, t.id, actor, uuid4(), EditRevision(expected_revision=o.revision)
                )
                print("PASS: order now eligible for picking and revalidation")
        finally:
            await db.rollback()
            print("Original order unchanged")


asyncio.run(main())
