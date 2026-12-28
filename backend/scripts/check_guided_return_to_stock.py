"""Rollback-only return regression using the local cancellation fixture."""

import asyncio
from uuid import UUID, uuid4

from sqlalchemy import select

import app.main  # noqa: F401 - initialize application models before standalone checks
from app.core.problems import CommandProblem
from app.db.session import SessionFactory
from app.modules.fulfilment import cancellation, router
from app.modules.fulfilment.models import PickScan, PickTask, UnpickTask
from app.modules.identity.authorization import ActorContext
from app.modules.inventory.models import StockMovement


async def check(damaged):
    async with SessionFactory() as db:
        try:
            task = await db.scalar(
                select(PickTask).where(
                    PickTask.order_id == UUID("b21523b0-80bc-415c-9f47-44e26911f541")
                )
            )
            work = await db.scalar(
                select(UnpickTask).where(
                    UnpickTask.pick_task_id == task.id, UnpickTask.finished_at.is_(None)
                )
            )
            assert work, "Fixture already returned"
            details = (
                await router.list_unpick(task.store_id, task.id, db, ActorContext(task.picker_id))
            )[0]
            assert details.id == work.id and details.product_name == "Tata Tea Gold Leaf Tea"
            assert details.batch == "BATCH-04A" and details.bin_code == "A-01-AMBIENT"
            assert details.quantity == 1 and details.bag_labels
            print("PASS: authoritative product, batch, shelf, quantity and labels")
            try:
                await router.list_unpick(task.store_id, task.id, db, ActorContext(uuid4()))
            except CommandProblem:
                print("PASS: unrelated actor denied")
            else:
                raise AssertionError("Unauthorized read")
            body = cancellation.UnpickInput(
                sku_id=details.sku_id,
                lot_id=details.lot_id,
                bin_id=details.bin_id,
                quantity=details.quantity,
                bag_labels=details.bag_labels,
                damaged=damaged,
            )

            async def rejects(b, code):
                try:
                    await cancellation.record_unpick(
                        db, task.store_id, task.id, work.id, task.picker_id, uuid4(), b
                    )
                except CommandProblem as e:
                    assert e.code == code, e.code
                else:
                    raise AssertionError("Invalid return accepted")

            await rejects(
                body.model_copy(update={"bag_labels": ["wrong"]}), "UNPICK_BAG_SCAN_MISMATCH"
            )
            await rejects(body.model_copy(update={"bin_id": uuid4()}), "UNPICK_SCAN_MISMATCH")
            print("PASS: wrong label and shelf rejected")
            scan = await db.get(PickScan, work.scan_id)
            before = scan.in_custody
            result = await cancellation.record_unpick(
                db, task.store_id, task.id, work.id, task.picker_id, uuid4(), body
            )
            await db.flush()
            move = await db.get(StockMovement, result.movement_id)
            assert move.picked_delta == -details.quantity and move.physical_delta == 0
            assert scan.in_custody == before - details.quantity
            if damaged:
                assert move.kind == "UNPICK_TO_BLOCKED" and move.blocked_delta == details.quantity
            else:
                assert move.kind == "UNPICK_TO_SELLABLE" and move.sellable_delta == details.quantity
            assert all(b.state == "VOIDED" for b in await cancellation.return_bags(db, scan.id))
            await rejects(body, "UNPICK_ALREADY_RECORDED")
            print(
                "PASS: "
                + ("damaged to blocked" if damaged else "eligible intact to sellable")
                + ", bag voided, duplicate prevented"
            )
        finally:
            await db.rollback()
            print("Rolled back; actual order unchanged")


async def main():
    await check(False)
    await check(True)


asyncio.run(main())
