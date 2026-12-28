"""Regression against the blocked local test order; no changes committed."""

import asyncio
from uuid import UUID, uuid4

import app.main  # noqa: F401 - initialize application models before standalone checks
from app.core.problems import CommandProblem
from app.db.session import SessionFactory
from app.modules.fulfilment import packing, picking, router, shortage
from app.modules.fulfilment.models import PickTask
from app.modules.identity.authorization import ActorContext, PermissionCode, has_permission
from app.modules.orders.carts import EditRevision
from app.modules.orders.models import Order


async def main():
    async with SessionFactory() as db:
        try:
            t = await db.get(PickTask, UUID("88e7023c-0518-470a-a96b-0e8324b33647"))
            o = await db.get(Order, t.order_id)
            work = await picking.work_view(db, t)
            assert sum(row_item.ordered - row_item.cancelled for row_item in work.lines) == 2
            assert sum(row_item.picked for row_item in work.lines) == 1
            print("PASS: actual order progress 1/2")
            picker = ActorContext(t.picker_id)
            reports = await router.list_short(t.store_id, t.id, db, picker)
            report = next(r for r in reports if r.state == "UNRESOLVED")
            assert (
                report.product_name == "Aashirvaad Shudh Chakki Atta" and report.reason == "DAMAGED"
            )
            print("PASS: assigned Picker can view named shortage")
            try:
                await router.list_short(t.store_id, t.id, db, ActorContext(uuid4()))
            except CommandProblem as e:
                assert e.code == "STORE_SCOPE_DENIED"
            else:
                raise AssertionError("unassigned read accepted")
            print("PASS: unrelated actor denied")
            manager = UUID("79120796-0d1a-4d79-b1c5-479cf53e79b1")
            assert await has_permission(
                db,
                ActorContext(manager, True),
                PermissionCode.FULFILMENT_MONITOR,
                store_id=t.store_id,
            )
            try:
                await packing.finish_packing(
                    db,
                    t.store_id,
                    t.id,
                    t.picker_id,
                    uuid4(),
                    EditRevision(expected_revision=o.revision),
                )
            except CommandProblem as e:
                assert e.code == "PICK_LINES_UNRESOLVED"
            else:
                raise AssertionError("unresolved packing accepted")
            print("PASS: incomplete order remains blocked")
            await shortage.retry_shortage(
                db,
                t.store_id,
                t.id,
                report.id,
                manager,
                uuid4(),
                EditRevision(expected_revision=o.revision),
            )
            after = await router.list_short(t.store_id, t.id, db, picker)
            found = next(r for r in after if r.id == report.id)
            assert found.still_unallocated == 1 and found.state == "UNRESOLVED"
            print("PASS: no unsafe substitute allocated when no eligible replacement exists")
            await shortage.cancel_shortage(
                db,
                t.store_id,
                t.id,
                report.id,
                manager,
                uuid4(),
                EditRevision(expected_revision=o.revision),
            )
            work = await picking.work_view(db, t)
            assert sum(row_item.ordered - row_item.cancelled for row_item in work.lines) == 1
            assert sum(row_item.picked for row_item in work.lines) == 1
            result = await packing.finish_packing(
                db,
                t.store_id,
                t.id,
                t.picker_id,
                uuid4(),
                EditRevision(expected_revision=o.revision),
            )
            assert result.status == "PACKED"
            print("PASS: approved shortage cancellation allows sealed order to become PACKED")
        finally:
            await db.rollback()
            print("All writes rolled back; original order unchanged")


asyncio.run(main())
