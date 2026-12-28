"""Regression on local assigned picking task; all writes rolled back."""

import asyncio
from uuid import uuid4

from sqlalchemy import select

import app.main  # noqa: F401 - initialize application models before standalone checks
from app.core.problems import CommandProblem
from app.db.session import SessionFactory
from app.modules.fulfilment import packing
from app.modules.fulfilment.models import BagEvent, BagItem, OrderBag, PickScan, PickTask
from app.modules.orders.models import Order


async def main():
    async with SessionFactory() as db:
        try:
            task = await db.scalar(
                select(PickTask)
                .join(Order, Order.id == PickTask.order_id)
                .where(
                    PickTask.state == "PICKING",
                    Order.status == "PICKING",
                    Order.safety_blocked.is_(False),
                )
                .limit(1)
            )
            assert task and task.picker_id
            store, tid, actor = task.store_id, task.id, task.picker_id

            async def reject(bag, who, code):
                try:
                    await packing.delete_open_bag(db, store, tid, bag, who, uuid4())
                except CommandProblem as exc:
                    assert exc.code == code, exc.code
                else:
                    raise AssertionError("unexpected successful deletion")

            sealed = await db.scalar(
                select(OrderBag).where(OrderBag.task_id == tid, OrderBag.state == "SEALED")
            )
            assert sealed
            await reject(sealed.id, actor, "ORDER_BAG_NOT_OPEN")
            print("PASS: sealed bag protected")
            empty = await packing.create_bag(db, store, tid, actor, uuid4(), packing.BagCreate())
            await reject(empty.id, uuid4(), "PICK_TASK_NOT_ASSIGNED")
            print("PASS: other picker denied")
            key = uuid4()
            result = await packing.delete_open_bag(db, store, tid, empty.id, actor, key)
            assert result.state == "VOIDED"
            await reject(empty.id, actor, "ORDER_BAG_NOT_OPEN")
            assert await db.scalar(
                select(BagEvent).where(
                    BagEvent.bag_id == empty.id,
                    BagEvent.action == "VOID_OPEN",
                    BagEvent.request_id == key,
                )
            )
            print("PASS: empty bag voided and audited")
            # Fixture only: free an existing picked unit for the filled-bag scenario.
            # This setup and every subsequent write are rolled back.
            item = await db.scalar(select(BagItem).where(BagItem.bag_id == sealed.id))
            assert item
            sid, qty = item.pick_scan_id, item.quantity
            scan = await db.get(PickScan, sid)
            before = scan.in_custody
            sealed.state = "VOIDED"
            await db.flush()
            bag = await packing.create_bag(db, store, tid, actor, uuid4(), packing.BagCreate())
            await packing.add_to_bag(
                db,
                store,
                tid,
                bag.id,
                actor,
                uuid4(),
                packing.BagPut(pick_scan_id=sid, quantity=qty),
            )
            await db.flush()
            result = await packing.delete_open_bag(db, store, tid, bag.id, actor, uuid4())
            assert result.state == "VOIDED"
            assert (await db.get(BagItem, (bag.id, sid))).quantity == qty
            from app.modules.fulfilment.picking import work_view

            assert bag.id not in {b.id for b in (await work_view(db, task)).bags}
            assert scan.in_custody == before
            new = await packing.create_bag(db, store, tid, actor, uuid4(), packing.BagCreate())
            await packing.add_to_bag(
                db,
                store,
                tid,
                new.id,
                actor,
                uuid4(),
                packing.BagPut(pick_scan_id=sid, quantity=qty),
            )
            await db.flush()
            assert (await db.get(BagItem, (new.id, sid))).quantity == qty
            print("PASS: filled bag deletion preserves picked custody and permits repacking")
            try:
                await packing.create_bag(
                    db, store, tid, actor, uuid4(), packing.BagCreate(label_code=bag.label_code)
                )
            except CommandProblem as exc:
                assert exc.code == "BAG_LABEL_ALREADY_USED"
            else:
                raise AssertionError("deleted label reused")
            print("PASS: retired label cannot be reused")
        finally:
            await db.rollback()
            print("All test writes rolled back")


asyncio.run(main())
