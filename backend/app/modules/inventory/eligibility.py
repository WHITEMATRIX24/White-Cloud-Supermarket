from datetime import date
from uuid import UUID

from sqlalchemy import func, select
from sqlalchemy.ext.asyncio import AsyncSession

from app.core.problems import CommandProblem
from app.modules.audit.service import record_event
from app.modules.inventory.custody import (
    RELEASABLE_CAUSES,
    block_units,
    lock_custody,
    record_movement,
)
from app.modules.inventory.exceptions import hold_outputs, record_safety_hold
from app.modules.inventory.models import AssemblyBatch, Lot, StockReceipt


async def lot_details(
    db: AsyncSession, store_id: UUID, lot_id: UUID
) -> tuple[Lot, UUID, UUID | None]:
    row = (
        await db.execute(
            select(
                Lot,
                func.coalesce(StockReceipt.received_by, AssemblyBatch.actor_id),
                StockReceipt.supplier_id,
            )
            .outerjoin(StockReceipt, StockReceipt.id == Lot.stock_receipt_id)
            .outerjoin(AssemblyBatch, AssemblyBatch.id == Lot.assembly_id)
            .where(Lot.id == lot_id, Lot.store_id == store_id)
            .execution_options(populate_existing=True)
        )
    ).one_or_none()
    if row is None:
        raise CommandProblem(404, "LOT_NOT_FOUND")
    return row[0], row[1], row[2]


async def sku_has_lot_history(db: AsyncSession, sku_id: UUID) -> bool:
    return await db.scalar(select(Lot.id).where(Lot.sku_id == sku_id).limit(1)) is not None


async def has_version_lots(db: AsyncSession, store_id: UUID, version_id: UUID) -> bool:
    return (
        await db.scalar(
            select(Lot.id)
            .where(Lot.store_id == store_id, Lot.product_version_id == version_id)
            .limit(1)
        )
        is not None
    )


def received_versions(store_id: UUID):
    return select(Lot.product_version_id).where(Lot.store_id == store_id).distinct()


async def store_version_ids(
    db: AsyncSession, store_id: UUID, after: UUID | None, limit: int
) -> list[UUID]:
    stmt = received_versions(store_id)
    if after is not None:
        stmt = stmt.where(Lot.product_version_id > after)
    return list(await db.scalars(stmt.order_by(Lot.product_version_id).limit(limit)))


async def version_lot_ids(
    db: AsyncSession, store_id: UUID, version_id: UUID, *, limit: int | None = None
) -> list[UUID]:
    return list(
        await db.scalars(
            select(Lot.id)
            .where(Lot.store_id == store_id, Lot.product_version_id == version_id)
            .order_by(Lot.id)
            .limit(limit)
        )
    )


async def defer_authenticity_hold(
    db: AsyncSession,
    store_id: UUID,
    lot_ids: list[UUID],
    request_id: UUID,
    actor_id: UUID,
    cause: str,
) -> None:
    for lot_id in sorted(lot_ids):
        stock = await lock_custody(db, store_id, lot_id, sku_locked=True)
        lot = stock.lot
        if not (lot.sellable_on_hand or lot.reserved or lot.picked_for_orders):
            await hold_outputs(db, lot, cause, request_id, actor_id)
        if lot.sellable_on_hand or lot.reserved or lot.picked_for_orders:
            await record_safety_hold(db, lot, cause, request_id, actor_id=actor_id)


async def sellable_lots(
    db: AsyncSession, store_id: UUID, version_id: UUID, label_id: UUID, mrp_paise: int
) -> list[Lot]:
    return list(
        await db.scalars(
            select(Lot)
            .where(
                Lot.store_id == store_id,
                Lot.product_version_id == version_id,
                Lot.label_version_id == label_id,
                Lot.pack_mrp_paise == mrp_paise,
                Lot.status == "LIVE",
                Lot.safety_hold.is_(False),
                Lot.sellable_on_hand > Lot.reserved,
            )
            .order_by(Lot.expires_on.asc().nulls_last(), Lot.id)
            .execution_options(populate_existing=True)
        )
    )


async def has_other_sellable_version(
    db: AsyncSession, store_id: UUID, sku_id: UUID, version_id: UUID
) -> bool:
    return (
        await db.scalar(
            select(Lot.id)
            .where(
                Lot.store_id == store_id,
                Lot.sku_id == sku_id,
                Lot.product_version_id != version_id,
                Lot.sellable_on_hand > 0,
            )
            .limit(1)
        )
        is not None
    )


async def move_eligibility(
    db: AsyncSession,
    lot: Lot,
    *,
    destination: str,
    decision_id: UUID,
    request_id: UUID,
    actor_id: UUID,
    reason: str,
    sequence: int = 1,
    hold_cause: str = "OTHER",
) -> int:
    """Called by the review coordinator after locking the SKU and validating the decision."""
    stock = await lock_custody(db, lot.store_id, lot.id, sku_locked=True)
    locked = stock.lot
    stock.require_unallocated()
    if locked.assembly_id is not None and destination == "LIVE":
        from app.modules.authenticity.service import lot_decision
        from app.modules.inventory.assembly import validate_output

        decision = await lot_decision(db, locked.id)
        if not decision or decision.id != decision_id or decision.outcome != "RELEASED":
            raise CommandProblem(409, "ASSEMBLY_RELEASE_DECISION_REQUIRED")
        await validate_output(db, locked, actor_id)
    if locked.safety_hold and destination == "LIVE":
        raise CommandProblem(409, "STOCK_RECONCILIATION_REQUIRED")
    stock.validate()
    before = stock.snapshot()
    delta = 0
    if destination == "LIVE":
        if (
            locked.status not in ("PENDING", "HELD")
            or locked.sellable_on_hand
            or not locked.blocked_on_hand
        ):
            raise CommandProblem(409, "LOT_NOT_RELEASABLE")
        eligible = [hold for hold in stock.holds.values() if hold.cause in RELEASABLE_CAUSES]
        if not eligible:
            raise CommandProblem(409, "LOT_DISPOSITION_REQUIRED", locked.blocked_cause)
        for hold in eligible:
            row = stock.location(hold.bin_id)
            qty = hold.quantity
            stock.classify(db, row, hold.cause, -qty)
            stock.change(row, "blocked_on_hand", -qty)
            stock.change(row, "sellable_on_hand", qty)
            delta += qty
        kind = "QUARANTINE_RELEASE"
    else:
        delta = -locked.sellable_on_hand
        kind = "QUARANTINE_HOLD"
        # A lot-wide decision applies to units that were still eligible for verification.
        for hold in list(stock.holds.values()):
            if hold.cause in RELEASABLE_CAUSES and hold.cause != hold_cause:
                row = stock.location(hold.bin_id)
                qty = hold.quantity
                stock.classify(db, row, hold.cause, -qty)
                stock.classify(db, row, hold_cause, qty)
        for row in stock.bins.values():
            if row.sellable_on_hand:
                block_units(db, stock, row, hold_cause, row.sellable_on_hand)
    if destination != "LIVE":
        # Looking up linked assemblies can autoflush the source lot.
        stock.set_legacy_cause()
        await hold_outputs(db, locked, hold_cause, request_id, actor_id)
    locked.status = destination
    if delta:
        await record_movement(
            db,
            stock,
            before,
            kind=kind,
            reason=reason,
            request_id=request_id,
            operation_id=decision_id,
            actor_id=actor_id,
            approval_actor_id=actor_id,
            sequence=sequence,
        )
    elif before["blocked"] != stock.snapshot()["blocked"]:
        # The decision and audit record preserve a reclassification with zero bucket deltas.
        stock.set_legacy_cause()
        stock.summary.version += 1
    record_event(
        db,
        action="inventory.lot.eligibility",
        outcome="SUCCESS",
        target_type="lot",
        target_id=lot.id,
        actor_user_id=actor_id,
        store_id=lot.store_id,
        request_id=request_id,
        facts={
            "destination": destination,
            "sellable_delta": str(delta),
            "decision_id": str(decision_id),
            "reason": reason,
            "blocked_cause": locked.blocked_cause,
        },
    )
    await db.flush()
    return abs(delta)


def meets_shelf_life(expires_on: date | None, earliest: date, expiry_required: bool) -> bool:
    return (not expiry_required) if expires_on is None else expires_on >= earliest
