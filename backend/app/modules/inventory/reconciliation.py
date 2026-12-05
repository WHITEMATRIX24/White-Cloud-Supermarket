from collections import defaultdict
from datetime import datetime
from uuid import UUID

from sqlalchemy import func, select, update
from sqlalchemy.ext.asyncio import AsyncSession

from app.core.problems import CommandProblem
from app.modules.audit.service import record_event
from app.modules.delivery_capacity.allocations import capacity_mismatches
from app.modules.fulfilment.picking import picked_totals
from app.modules.inventory.custody import BUCKET_FIELDS, buckets
from app.modules.inventory.exceptions import report_issue
from app.modules.inventory.expiry import assess_expiry
from app.modules.inventory.integrity_models import (
    BlockedCustody,
    InventoryException,
    LotBinBalance,
    ReconciliationRun,
)
from app.modules.inventory.models import Lot, StockMovement, StoreInventory
from app.modules.inventory.reservations import reserved_totals
from app.modules.platform.stores import lock_operating_store


async def lock_store_job(db: AsyncSession, store_id: UUID, job: str) -> None:
    await db.execute(
        select(func.pg_advisory_xact_lock(func.hashtextextended(f"inventory:{job}:{store_id}", 0)))
    )


def _totals(rows) -> dict[str, int]:
    totals = dict.fromkeys(BUCKET_FIELDS, 0)
    for row in rows:
        for field, qty in buckets(row).items():
            totals[field] += qty
    return totals


async def reconcile(
    db: AsyncSession,
    store_id: UUID,
    at: datetime,
    timezone: str,
    key: UUID,
    actor_id: UUID | None = None,
) -> ReconciliationRun:
    await lock_operating_store(db, store_id)
    await lock_store_job(db, store_id, "reconciliation")
    replay = await db.scalar(
        select(ReconciliationRun).where(
            ReconciliationRun.store_id == store_id,
            ReconciliationRun.request_id == key,
            ReconciliationRun.actor_id == actor_id,
        )
    )
    if replay is not None:
        return replay
    summaries = list(
        await db.scalars(
            select(StoreInventory)
            .where(StoreInventory.store_id == store_id)
            .order_by(StoreInventory.sku_id)
            .with_for_update()
            .execution_options(populate_existing=True)
        )
    )
    lots = list(
        await db.scalars(
            select(Lot)
            .where(Lot.store_id == store_id, Lot.sku_id.in_([x.sku_id for x in summaries]))
            .execution_options(populate_existing=True)
        )
    )
    orphaned = list(
        await db.scalars(
            select(Lot).where(
                Lot.store_id == store_id,
                ~select(StoreInventory.sku_id)
                .where(StoreInventory.store_id == store_id, StoreInventory.sku_id == Lot.sku_id)
                .exists(),
            )
        )
    )
    lot_ids = [lot.id for lot in lots]
    bins_by_lot = defaultdict(list)
    for row in await db.scalars(select(LotBinBalance).where(LotBinBalance.lot_id.in_(lot_ids))):
        bins_by_lot[row.lot_id].append(row)
    holds_by_bin = defaultdict(int)
    unclassified_lots = set()
    for hold in await db.scalars(select(BlockedCustody).where(BlockedCustody.lot_id.in_(lot_ids))):
        holds_by_bin[hold.lot_id, hold.bin_id] += hold.quantity
        if hold.cause == "UNCLASSIFIED":
            unclassified_lots.add(hold.lot_id)
    ledger_fields = [func.sum(getattr(StockMovement, delta)) for delta in BUCKET_FIELDS.values()]
    movements = {
        row[0]: dict(zip(BUCKET_FIELDS, map(int, row[1:]), strict=True))
        for row in (
            await db.execute(
                select(StockMovement.lot_id, *ledger_fields)
                .where(StockMovement.lot_id.in_(lot_ids))
                .group_by(StockMovement.lot_id)
            )
        ).all()
    }
    findings = {}

    async def issue(
        code: str,
        details: dict,
        *,
        lot: Lot | None = None,
        sku: UUID | None = None,
        scope: str = "reconcile",
    ):
        scope_key = f"{scope}:{code}:{lot.id if lot else sku or store_id}"
        findings[scope_key] = {
            "code": code,
            "lot_id": str(lot.id) if lot else None,
            "sku_id": str(lot.sku_id) if lot else str(sku) if sku else None,
            "details": details,
        }
        await report_issue(
            db,
            store_id,
            code,
            key,
            details,
            lot_id=lot.id if lot else None,
            sku_id=lot.sku_id if lot else sku,
            scope=scope,
        )

    reserved_by_bin = await reserved_totals(db, store_id)
    picked_by_bin = await picked_totals(db, store_id)
    for detail in await capacity_mismatches(db, store_id):
        await issue(
            "CAPACITY_ALLOCATION_MISMATCH",
            detail,
            scope=f"reconcile:{detail['window_id']}:{detail['state']}",
        )
    for lot in orphaned:
        await issue("STORE_SKU_REFERENCE_MISSING", {}, lot=lot)
    lots_by_sku = defaultdict(list)
    for lot in lots:
        lots_by_sku[lot.sku_id].append(lot)
        lot_values = buckets(lot)
        bin_values = _totals(bins_by_lot[lot.id])
        if not bins_by_lot[lot.id] or bin_values != lot_values:
            await issue("LOT_BIN_MISMATCH", {"actual": lot_values, "bins": bin_values}, lot=lot)
        ledger = movements.get(lot.id)
        if ledger != lot_values:
            await issue("LEDGER_MISMATCH", {"actual": lot_values, "ledger": ledger}, lot=lot)
        invalid_bins = [
            str(row.bin_id)
            for row in bins_by_lot[lot.id]
            if row.blocked_on_hand != holds_by_bin[lot.id, row.bin_id]
        ]
        if invalid_bins or lot.id in unclassified_lots:
            await issue(
                "BLOCKED_CLASSIFICATION_REQUIRED",
                {"bins_with_mismatch": invalid_bins, "unclassified": lot.id in unclassified_lots},
                lot=lot,
            )
        if any(value < 0 for row in [lot, *bins_by_lot[lot.id]] for value in buckets(row).values()):
            await issue("NEGATIVE_STOCK", {"actual": lot_values}, lot=lot)
        wrong_reserved = {
            str(row.bin_id): {
                "reserved": row.reserved,
                "allocations": reserved_by_bin.get((lot.id, row.bin_id), 0),
            }
            for row in bins_by_lot[lot.id]
            if row.reserved != reserved_by_bin.get((lot.id, row.bin_id), 0)
        }
        if wrong_reserved:
            await issue("RESERVATION_ALLOCATION_MISMATCH", {"bins": wrong_reserved}, lot=lot)
        picked_bins = {
            str(row.bin_id): {"picked": row.picked_for_orders, "scans": expected}
            for row in bins_by_lot[lot.id]
            if row.picked_for_orders != (expected := picked_by_bin.get((lot.id, row.bin_id), 0))
        }
        if picked_bins:
            await issue(
                "PICK_CUSTODY_MISMATCH",
                {"bins": picked_bins},
                lot=lot,
            )
        if lot.sellable_on_hand:
            try:
                expiry = await assess_expiry(db, lot, at, timezone)
            except CommandProblem as error:
                await issue(error.code, {"timezone": timezone})
            else:
                if expiry in {"EXPIRY", "SHORT_SHELF_LIFE", "MISSING_EXPIRY"}:
                    await issue(
                        "INELIGIBLE_SELLABLE_STOCK",
                        {"cause": expiry, "sellable": lot.sellable_on_hand},
                        lot=lot,
                    )
    for row in summaries:
        actual = buckets(row)
        expected = _totals(lots_by_sku[row.sku_id])
        if actual != expected:
            await issue("STORE_SKU_MISMATCH", {"actual": actual, "lots": expected}, sku=row.sku_id)
        if min(actual.values()) < 0:
            await issue("NEGATIVE_STORE_STOCK", {"actual": actual}, sku=row.sku_id)

    resolved = update(InventoryException).where(
        InventoryException.store_id == store_id,
        InventoryException.issue_key.like("reconcile:%"),
        InventoryException.resolved_at.is_(None),
    )
    if findings:
        resolved = resolved.where(InventoryException.issue_key.not_in(findings))
    await db.execute(resolved.values(resolved_at=at))
    run = ReconciliationRun(
        store_id=store_id,
        request_id=key,
        actor_id=actor_id,
        issue_count=len(findings),
        findings=list(findings.values()),
    )
    db.add(run)
    await db.flush()
    record_event(
        db,
        action="inventory.reconcile",
        outcome="SUCCESS",
        target_type="reconciliation_run",
        target_id=run.id,
        actor_user_id=actor_id,
        store_id=store_id,
        request_id=key,
        facts={"issue_count": str(run.issue_count)},
    )
    return run
