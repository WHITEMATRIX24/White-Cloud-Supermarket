"""One-time local test-fixture retirement. Never run in production."""

import argparse
import asyncio
from datetime import UTC, datetime
from uuid import uuid4

from sqlalchemy import select, text

import app.main  # noqa: F401
from app.core.config import settings
from app.db.session import SessionFactory
from app.modules.audit.service import record_event
from app.modules.catalogue.models import Sku
from app.modules.inventory.custody import lock_custody, record_movement
from app.modules.inventory.integrity_models import InventoryException
from app.modules.inventory.models import Lot
from app.modules.inventory.reconciliation import reconcile

CODES = {
    "GTIN-03017620422003",
    "WC-ATTA-5KG",
    "WC-BANANA-500G",
    "WC-MILK-1L",
    "WC-TEA-500G",
}


async def retire(apply):
    assert settings.app_env == "local", "Local fixtures only"
    async with SessionFactory() as db:
        rows = list(await db.scalars(select(Sku).where(Sku.sku_code.in_(CODES))))
        assert {s.sku_code for s in rows} == CODES
        assert all(not s.is_active for s in rows)
        ids = [s.id for s in rows]
        lots = list(
            await db.scalars(select(Lot).where(Lot.sku_id.in_(ids)).order_by(Lot.sku_id, Lot.id))
        )
        assert len(lots) == 5, "Unexpected additional lots; inspect manually"
        stores = {lot.store_id for lot in lots}
        # Remove only the known abandoned, entirely blank local count draft.
        from uuid import UUID

        from app.modules.inventory.integrity_models import CountLine, CountSession, InventoryRequest

        draft_id = UUID("aca755a6-2a19-43e6-8fb3-6ddf4a2fced7")
        draft = await db.get(CountSession, draft_id, with_for_update=True)
        if draft:
            lines = list(
                await db.scalars(select(CountLine).where(CountLine.session_id == draft.id))
            )
            assert draft.submitted_at is None and draft.review_status is None and len(lines) == 1
            assert all(
                row_item.lot_id in {lot.id for lot in lots}
                and row_item.observed is None
                and row_item.evidence_id is None
                for row_item in lines
            )
            assert not await db.scalar(
                select(CountSession.id).where(CountSession.recount_of_id == draft.id).limit(1)
            )
            assert not await db.scalar(
                select(InventoryRequest.id)
                .where(InventoryRequest.count_line_id.in_([row_item.id for row_item in lines]))
                .limit(1)
            )
            print("Preserving immutable empty count draft as historical record", flush=True)
        preflight = [
            (
                "select count(*) from orders o join order_items i on "
                "i.order_id=o.id join skus s on s.id=i.sku_id where s.sku_code in "
                ":codes and o.status not in ('CANCELLED','DELIVERED')"
            ),
            (
                "select count(*) from carts c join cart_items i on i.cart_id=c.id "
                "join skus s on s.id=i.sku_id where s.sku_code in :codes and "
                "c.status='ACTIVE'"
            ),
            (
                "select count(*) from inventory_requests r join lots l on "
                "l.id=r.lot_id join skus s on s.id=l.sku_id where s.sku_code in "
                ":codes and r.state='PENDING'"
            ),
            (
                "select count(*) from stock_count_lines cl join "
                "stock_count_sessions cs on cs.id=cl.session_id join lots l on "
                "l.id=cl.lot_id join skus s on s.id=l.sku_id where s.sku_code in "
                ":codes and (cs.submitted_at is null or "
                "cs.review_status='PENDING') and cs.id <> "
                "'aca755a6-2a19-43e6-8fb3-6ddf4a2fced7'"
            ),
            (
                "select count(*) from store_listings l join skus s on "
                "s.id=l.sku_id where s.sku_code in :codes and l.enabled"
            ),
        ]
        from sqlalchemy import bindparam

        for query in preflight:
            assert (
                await db.scalar(
                    text(query).bindparams(bindparam("codes", expanding=True)),
                    {"codes": sorted(CODES)},
                )
                == 0
            ), query
        before_findings = {}
        for store in stores:
            run = await reconcile(db, store, datetime.now(UTC), "Asia/Kolkata", uuid4())
            before_findings[store] = {(x["code"], x["lot_id"], x["sku_id"]) for x in run.findings}
        total = 0
        for lot in lots:
            stock = await lock_custody(db, lot.store_id, lot.id)
            stock.require_unallocated()
            stock.validate()
            assert stock.lot.blocked_on_hand == 0
            assert stock.lot.physical_on_hand == stock.lot.sellable_on_hand
            qty = stock.lot.physical_on_hand
            key = uuid4()
            if qty:
                snapshot = stock.snapshot()
                for row in stock.bins.values():
                    n = row.sellable_on_hand
                    stock.change(row, "sellable_on_hand", -n)
                    stock.change(row, "physical_on_hand", -n)
                await record_movement(
                    db,
                    stock,
                    snapshot,
                    kind="ADJUSTMENT",
                    reason=(
                        "Remove obsolete synthetic local test stock; no real merchandise disposal"
                    ),
                    request_id=key,
                    operation_id=key,
                    actor_id=None,
                )
                total += qty
            assert stock.lot.physical_on_hand == 0
            if stock.lot.safety_hold:
                stock.lot.safety_hold = False
                record_event(
                    db,
                    action="inventory.local_fixture_retire",
                    outcome="SUCCESS",
                    target_type="lot",
                    target_id=lot.id,
                    actor_user_id=None,
                    store_id=lot.store_id,
                    request_id=key,
                    facts={
                        "reason": "Retired synthetic lot emptied; historical hold retained in audit"
                    },
                )
            for exc in await db.scalars(
                select(InventoryException).where(
                    InventoryException.lot_id == lot.id,
                    InventoryException.code == "SAFETY_HOLD_RECONCILIATION_REQUIRED",
                    InventoryException.resolved_at.is_(None),
                )
            ):
                exc.resolved_at = datetime.now(UTC)
            print("Retired", next(s.sku_code for s in rows if s.id == lot.sku_id), qty, flush=True)
        await db.flush()
        for store in stores:
            run = await reconcile(db, store, datetime.now(UTC), "Asia/Kolkata", uuid4())
            after = {(x["code"], x["lot_id"], x["sku_id"]) for x in run.findings}
            assert not (after - before_findings[store]), "New reconciliation issues"
            assert not any(
                x[1] in {str(row_item.id) for row_item in lots} or x[2] in {str(s) for s in ids}
                for x in after
            )
            print(
                "Reconciliation: no retired SKU findings; total findings",
                run.issue_count,
                flush=True,
            )
        if apply:
            await db.commit()
            print("COMMITTED", total, "synthetic units removed")
        else:
            await db.rollback()
            print("DRY RUN ROLLED BACK", total, "units")


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("--apply", action="store_true")
    asyncio.run(retire(parser.parse_args().apply))
