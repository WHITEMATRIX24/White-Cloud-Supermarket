from dataclasses import dataclass
from uuid import UUID, uuid4

from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession

from app.core.problems import CommandProblem
from app.modules.audit.service import record_event
from app.modules.catalogue.locks import lock_sku
from app.modules.inventory.integrity_models import BlockedCustody, LotBinBalance, MovementDetail
from app.modules.inventory.models import Bin, Lot, StockBuckets, StockMovement, StoreInventory

BUCKET_FIELDS = {
    "physical_on_hand": "physical_delta",
    "sellable_on_hand": "sellable_delta",
    "reserved": "reserved_delta",
    "picked_for_orders": "picked_delta",
    "blocked_on_hand": "blocked_delta",
}
RELEASABLE_CAUSES = ("RECEIVING", "AUTHENTICITY_HOLD")


def buckets(row: StockBuckets) -> dict[str, int]:
    return {field: getattr(row, field) for field in BUCKET_FIELDS}


@dataclass
class Custody:
    lot: Lot
    summary: StoreInventory
    bins: dict[UUID, LotBinBalance]
    holds: dict[tuple[UUID, str], BlockedCustody]

    def snapshot(self) -> dict:
        return {
            "lot": buckets(self.lot),
            "store_sku": buckets(self.summary) | {"revision": self.summary.version},
            "bins": {str(key): buckets(row) for key, row in self.bins.items()},
            "blocked": {
                f"{bin_id}/{cause}": row.quantity for (bin_id, cause), row in self.holds.items()
            },
        }

    def change(self, row: LotBinBalance, field: str, delta: int) -> None:
        for target in (row, self.lot, self.summary):
            setattr(target, field, getattr(target, field) + delta)

    def classify(self, db: AsyncSession, row: LotBinBalance, cause: str, delta: int) -> None:
        key = (row.bin_id, cause)
        hold = self.holds.get(key)
        if hold is None:
            hold = BlockedCustody(lot_id=row.lot_id, bin_id=row.bin_id, cause=cause, quantity=0)
            db.add(hold)
            self.holds[key] = hold
        hold.quantity += delta
        if not hold.quantity:
            del self.holds[key]
            if hold in db.new:
                db.expunge(hold)
            else:
                db.sync_session.delete(hold)

    def set_legacy_cause(self) -> None:
        causes = {cause for _, cause in self.holds}
        self.lot.blocked_cause = (
            next(iter(causes)) if len(causes) == 1 else ("MIXED" if causes else "NONE")
        )

    def require_unallocated(self) -> None:
        if self.lot.reserved or self.lot.picked_for_orders:
            raise CommandProblem(409, "STOCK_RECONCILIATION_REQUIRED")

    def require_revision(self, expected: int) -> None:
        if self.summary.version != expected:
            raise CommandProblem(409, "INVENTORY_REVISION_CONFLICT")

    def validate(self) -> None:
        if any(
            not 0 <= getattr(self.lot, field) <= getattr(self.summary, field)
            or getattr(self.lot, field) != sum(getattr(row, field) for row in self.bins.values())
            for field in BUCKET_FIELDS
        ) or any(
            row.blocked_on_hand
            != sum(
                hold.quantity for (bin_id, _), hold in self.holds.items() if bin_id == row.bin_id
            )
            for row in self.bins.values()
        ):
            raise CommandProblem(409, "STOCK_RECONCILIATION_REQUIRED")

    def location(self, bin_id: UUID) -> LotBinBalance:
        row = self.bins.get(bin_id)
        if row is None:
            raise CommandProblem(404, "LOT_BIN_NOT_FOUND")
        return row


async def lock_custody(
    db: AsyncSession, store_id: UUID, lot_id: UUID, *, sku_locked: bool = False
) -> Custody:
    sku_id = await db.scalar(select(Lot.sku_id).where(Lot.id == lot_id, Lot.store_id == store_id))
    if sku_id is None:
        raise CommandProblem(404, "LOT_NOT_FOUND")
    if not sku_locked:
        await lock_sku(db, sku_id)
    summary = await db.get(
        StoreInventory, (store_id, sku_id), with_for_update=True, populate_existing=True
    )
    lot = await db.get(Lot, lot_id, with_for_update=True, populate_existing=True)
    if summary is None or lot is None:
        raise CommandProblem(409, "STOCK_RECORD_MISSING")
    rows = await db.scalars(
        select(LotBinBalance)
        .where(LotBinBalance.lot_id == lot_id)
        .order_by(LotBinBalance.bin_id)
        .with_for_update()
        .execution_options(populate_existing=True)
    )
    holds = await db.scalars(
        select(BlockedCustody)
        .where(BlockedCustody.lot_id == lot_id)
        .order_by(BlockedCustody.bin_id, BlockedCustody.cause)
        .with_for_update()
        .execution_options(populate_existing=True)
    )
    return Custody(
        lot, summary, {x.bin_id: x for x in rows}, {(x.bin_id, x.cause): x for x in holds}
    )


async def initialize_receiving_custody(db: AsyncSession, lot: Lot) -> None:
    db.add(LotBinBalance(lot_id=lot.id, bin_id=lot.bin_id, store_id=lot.store_id, **buckets(lot)))
    await db.flush()
    db.add(
        BlockedCustody(
            lot_id=lot.id, bin_id=lot.bin_id, cause="RECEIVING", quantity=lot.blocked_on_hand
        )
    )


def block_units(db: AsyncSession, stock: Custody, row: LotBinBalance, cause: str, qty: int) -> None:
    stock.change(row, "sellable_on_hand", -qty)
    stock.change(row, "blocked_on_hand", qty)
    stock.classify(db, row, cause, qty)


async def bin_transfer(
    db: AsyncSession,
    stock: Custody,
    source_id: UUID,
    destination_id: UUID,
    quantity: int,
    cause: str | None,
) -> None:
    stock.require_unallocated()
    stock.validate()
    if stock.lot.safety_hold:
        raise CommandProblem(409, "STOCK_RECONCILIATION_REQUIRED")
    source = stock.location(source_id)
    destination = stock.bins.get(destination_id)
    allowed = await db.scalar(
        select(Bin.id).where(
            Bin.id == destination_id, Bin.store_id == stock.lot.store_id, Bin.is_active
        )
    )
    if allowed is None:
        raise CommandProblem(404, "BIN_NOT_FOUND")
    if destination is None:
        destination = LotBinBalance(
            lot_id=stock.lot.id,
            bin_id=destination_id,
            store_id=stock.lot.store_id,
            **dict.fromkeys(BUCKET_FIELDS, 0),
        )
        db.add(destination)
        await db.flush()
        stock.bins[destination_id] = destination
    if cause:
        hold = stock.holds.get((source_id, cause))
        if hold is None or hold.quantity < quantity:
            raise CommandProblem(409, "INSUFFICIENT_CUSTODY")
        stock.classify(db, source, cause, -quantity)
        stock.classify(db, destination, cause, quantity)
        field = "blocked_on_hand"
    else:
        if source.sellable_on_hand < quantity:
            raise CommandProblem(409, "INSUFFICIENT_CUSTODY")
        field = "sellable_on_hand"
    for bucket in ("physical_on_hand", field):
        setattr(source, bucket, getattr(source, bucket) - quantity)
        setattr(destination, bucket, getattr(destination, bucket) + quantity)


async def record_movement(
    db: AsyncSession,
    stock: Custody,
    before: dict,
    *,
    kind: str,
    reason: str,
    request_id: UUID,
    operation_id: UUID,
    actor_id: UUID | None,
    sequence: int = 1,
    approval_actor_id: UUID | None = None,
) -> UUID:
    stock.validate()
    stock.set_legacy_cause()
    stock.summary.version += 1
    after = stock.snapshot()
    movement_id = uuid4()
    db.add(
        StockMovement(
            id=movement_id,
            lot_id=stock.lot.id,
            kind=kind,
            reason=kind,
            operation_id=operation_id,
            sequence=sequence,
            actor_user_id=actor_id,
            **{
                delta: after["lot"][field] - before["lot"][field]
                for field, delta in BUCKET_FIELDS.items()
            },
        )
    )
    record_event(
        db,
        action=f"inventory.{kind.lower()}",
        outcome="SUCCESS",
        target_type="lot",
        target_id=stock.lot.id,
        actor_user_id=actor_id,
        store_id=stock.lot.store_id,
        request_id=request_id,
        facts={
            "reason": reason,
            "movement_id": str(movement_id),
            "operation_id": str(operation_id),
        },
    )
    await db.flush()
    db.add(
        MovementDetail(
            movement_id=movement_id,
            request_id=request_id,
            approval_actor_id=approval_actor_id,
            before=before,
            after=after,
        )
    )
    return movement_id
