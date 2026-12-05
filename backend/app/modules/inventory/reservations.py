from collections import defaultdict
from dataclasses import dataclass
from datetime import datetime
from uuid import UUID, uuid4

from sqlalchemy import func, select
from sqlalchemy.ext.asyncio import AsyncSession

from app.core.problems import CommandProblem
from app.modules.authenticity.service import released_lot_ids
from app.modules.catalogue.locks import lock_sku
from app.modules.catalogue.models import ProductVersion
from app.modules.catalogue.publication import eligible_allocation_lots
from app.modules.inventory.custody import lock_custody, record_movement
from app.modules.inventory.expiry import assess_expiry
from app.modules.inventory.models import Bin, Lot
from app.modules.inventory.reservation_models import (
    Reservation,
    ReservationAllocation,
    ReservationLine,
)
from app.modules.platform.stores import store_timezone

UNSAFE_EXPIRY = {"EXPIRY", "SHORT_SHELF_LIFE", "MISSING_EXPIRY"}


@dataclass(frozen=True)
class Demand:
    item_id: UUID
    sku_id: UUID
    version_id: UUID
    quantity: int


async def lock_reservation_skus(db: AsyncSession, sku_ids) -> None:
    for sku_id in sorted(set(sku_ids)):
        await lock_sku(db, sku_id)


async def establish_reservation(
    db: AsyncSession,
    order_id: UUID,
    store_id: UUID,
    items: list[Demand],
    at: datetime,
    deadline: datetime,
    key: UUID,
    actor: UUID | None,
    fulfil_at: datetime,
    *,
    generation: int = 1,
) -> Reservation:
    reservation = Reservation(
        order_id=order_id,
        store_id=store_id,
        created_at=at,
        expires_at=deadline,
        generation=generation,
    )
    db.add(reservation)
    await db.flush()
    for item in sorted(items, key=lambda row: row.sku_id):
        line = ReservationLine(
            reservation_id=reservation.id,
            order_id=order_id,
            order_item_id=item.item_id,
            store_id=store_id,
            sku_id=item.sku_id,
            product_version_id=item.version_id,
            quantity=item.quantity,
        )
        db.add(line)
        await db.flush()
        await allocate_line(db, line, item.quantity, at, fulfil_at, key, actor)
    return reservation


async def allocate_line(
    db: AsyncSession,
    line: ReservationLine,
    qty: int,
    at: datetime,
    fulfil_at: datetime,
    key: UUID,
    actor: UUID | None,
    *,
    allow_partial: bool = False,
) -> int:
    version = await db.get(ProductVersion, line.product_version_id)
    if version is None or version.sku_id != line.sku_id:
        raise CommandProblem(409, "STOCK_UNAVAILABLE")
    candidates = await eligible_allocation_lots(db, line.store_id, version, at=at)
    stocks = {
        lot_id: await lock_custody(db, line.store_id, lot_id, sku_locked=True)
        for lot_id in sorted(lot.id for lot in candidates)
    }
    active_bins = set(
        await db.scalars(select(Bin.id).where(Bin.store_id == line.store_id, Bin.is_active))
    )
    timezone = await store_timezone(db, line.store_id)
    for lot in candidates:
        if not qty:
            break
        stock = stocks[lot.id]
        stock.validate()
        if stock.lot.safety_hold or stock.lot.status != "LIVE":
            continue
        if (
            await assess_expiry(db, stock.lot, max(at, fulfil_at), timezone, lock=True)
            in UNSAFE_EXPIRY
        ):
            continue
        before = stock.snapshot()
        allocations = []
        for bin_id, bin_row in stock.bins.items():
            available = bin_row.sellable_on_hand - bin_row.reserved
            take = min(available, qty)
            if bin_id not in active_bins or take <= 0:
                continue
            stock.change(bin_row, "reserved", take)
            qty -= take
            allocations.append((bin_id, take))
        if not allocations:
            continue
        movement = await record_movement(
            db,
            stock,
            before,
            kind="RESERVE",
            reason="ORDER_HOLD",
            request_id=key,
            operation_id=uuid4(),
            actor_id=actor,
        )
        db.add_all(
            ReservationAllocation(
                line_id=line.id,
                store_id=line.store_id,
                sku_id=line.sku_id,
                product_version_id=line.product_version_id,
                lot_id=lot.id,
                bin_id=bin_id,
                allocated=amount,
                movement_id=movement,
            )
            for bin_id, amount in allocations
        )
    if qty and not allow_partial:
        raise CommandProblem(409, "STOCK_UNAVAILABLE")
    await db.flush()
    return qty


async def live_reservation(db: AsyncSession, order_id: UUID) -> Reservation | None:
    return await db.scalar(
        select(Reservation)
        .where(
            Reservation.order_id == order_id,
            Reservation.state.in_(("ACTIVE", "FIRM")),
        )
        .with_for_update()
    )


async def active_stock(
    db: AsyncSession,
    reservation_id: UUID,
) -> list[tuple[ReservationLine, ReservationAllocation]]:
    result = await db.execute(
        select(ReservationLine, ReservationAllocation)
        .join(ReservationAllocation, ReservationAllocation.line_id == ReservationLine.id)
        .where(
            ReservationLine.reservation_id == reservation_id,
            ReservationAllocation.allocated
            > ReservationAllocation.released + ReservationAllocation.picked,
        )
        .order_by(
            ReservationLine.sku_id, ReservationAllocation.lot_id, ReservationAllocation.bin_id
        )
    )
    return [(line, row) for line, row in result]


async def release_stock(
    db: AsyncSession,
    allocations: list[ReservationAllocation],
    key: UUID,
    actor: UUID | None,
    reason: str,
) -> None:
    grouped = defaultdict(list)
    for allocation in allocations:
        grouped[allocation.sku_id, allocation.lot_id].append(allocation)
    for sku_id, lot_id in sorted(grouped):
        rows = grouped[sku_id, lot_id]
        stock = await lock_custody(db, rows[0].store_id, lot_id, sku_locked=True)
        stock.validate()
        before = stock.snapshot()
        for row in rows:
            location = stock.location(row.bin_id)
            if location.reserved < row.remaining:
                raise CommandProblem(409, "STOCK_RECONCILIATION_REQUIRED")
            stock.change(location, "reserved", -row.remaining)
            row.released = row.allocated - row.picked
        await record_movement(
            db,
            stock,
            before,
            kind="RESERVATION_RELEASE",
            reason=reason,
            request_id=key,
            operation_id=uuid4(),
            actor_id=actor,
        )


async def unsafe_stock(
    db: AsyncSession,
    store_id: UUID,
    allocations: list[tuple[ReservationLine, ReservationAllocation]],
    at: datetime,
    *,
    fulfil_at: datetime,
) -> list[tuple[ReservationLine, ReservationAllocation]]:
    timezone = await store_timezone(db, store_id)
    inactive_bins = set(
        await db.scalars(
            select(Bin.id).where(
                Bin.store_id == store_id,
                Bin.is_active.is_(False),
            )
        )
    )
    unsafe_lots = set()
    lot_ids = sorted({row.lot_id for _, row in allocations})
    released = await released_lot_ids(db, lot_ids)
    for lot_id in lot_ids:
        lot = await db.get(Lot, lot_id, populate_existing=True)
        if lot is None or lot.safety_hold or lot.status != "LIVE" or lot.id not in released:
            unsafe_lots.add(lot_id)
            continue
        version = await db.get(ProductVersion, lot.product_version_id)
        if (
            version is None
            or lot.label_version_id != version.label_version_id
            or lot.pack_mrp_paise != version.mrp_paise
            or await assess_expiry(db, lot, max(at, fulfil_at), timezone, lock=True)
            in UNSAFE_EXPIRY
        ):
            unsafe_lots.add(lot_id)
    return [
        (line, row)
        for line, row in allocations
        if row.lot_id in unsafe_lots or row.bin_id in inactive_bins
    ]


async def reserved_totals(db: AsyncSession, store_id: UUID) -> dict[tuple[UUID, UUID], int]:
    remaining = (
        ReservationAllocation.allocated
        - ReservationAllocation.released
        - ReservationAllocation.picked
    )
    rows = (
        await db.execute(
            select(
                ReservationAllocation.lot_id,
                ReservationAllocation.bin_id,
                func.sum(remaining),
            )
            .join(ReservationLine, ReservationLine.id == ReservationAllocation.line_id)
            .join(Reservation, Reservation.id == ReservationLine.reservation_id)
            .where(
                ReservationAllocation.store_id == store_id,
                Reservation.state.in_(("ACTIVE", "FIRM")),
                remaining > 0,
            )
            .group_by(ReservationAllocation.lot_id, ReservationAllocation.bin_id)
        )
    ).all()
    return {(lot, bin_id): int(qty) for lot, bin_id, qty in rows}
