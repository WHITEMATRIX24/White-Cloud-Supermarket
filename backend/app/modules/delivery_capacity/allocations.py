from datetime import datetime
from uuid import UUID

from sqlalchemy import func, select
from sqlalchemy.ext.asyncio import AsyncSession

from app.core.problems import CommandProblem
from app.modules.audit.service import record_event
from app.modules.delivery_capacity.models import CapacityAllocation, CapacityWindow
from app.modules.delivery_capacity.service import Candidate, create_window


async def locked_window(
    db: AsyncSession,
    store_id: UUID,
    candidate: Candidate,
    units: int,
) -> CapacityWindow:
    """Caller serializes window materialization with the store configuration lock."""
    row = candidate.persisted
    if row is None:
        if not candidate.fits(1, units):
            raise CommandProblem(409, "CAPACITY_UNAVAILABLE")
        row = create_window(db, store_id, candidate)
        await db.flush()
    else:
        row = await db.get(CapacityWindow, row.id, with_for_update=True, populate_existing=True)
    if row is None or row.store_id != store_id or not _fits(row, 1, units):
        raise CommandProblem(409, "CAPACITY_UNAVAILABLE")
    return row


def _fits(row: CapacityWindow, orders: int, units: int) -> bool:
    return (
        row.status == "OPEN"
        and row.held_orders + row.committed_orders + row.consumed_orders + orders <= row.max_orders
        and row.held_item_units + row.committed_item_units + row.consumed_item_units + units
        <= row.max_item_units
    )


async def hold_capacity(
    db: AsyncSession,
    order_id: UUID,
    row: CapacityWindow,
    units: int,
    key: UUID,
    actor: UUID | None,
) -> CapacityAllocation:
    if not _fits(row, 1, units):
        raise CommandProblem(409, "CAPACITY_UNAVAILABLE")
    row.held_orders += 1
    row.held_item_units += units
    row.revision += 1
    hold = CapacityAllocation(
        order_id=order_id, store_id=row.store_id, window_id=row.id, orders=1, item_units=units
    )
    db.add(hold)
    await db.flush()
    _event(db, hold, "hold", key, actor)
    return hold


async def live_capacity(
    db: AsyncSession,
    order_id: UUID,
) -> tuple[CapacityAllocation, CapacityWindow] | None:
    allocation = await db.scalar(
        select(CapacityAllocation)
        .where(
            CapacityAllocation.order_id == order_id,
            CapacityAllocation.state != "RELEASED",
        )
        .with_for_update()
    )
    if allocation is None:
        return None
    row = await db.get(
        CapacityWindow, allocation.window_id, with_for_update=True, populate_existing=True
    )
    if row is None:
        raise CommandProblem(409, "CAPACITY_RECONCILIATION_REQUIRED")
    return allocation, row


async def release_capacity(
    db: AsyncSession,
    allocation: CapacityAllocation,
    row: CapacityWindow,
    at: datetime,
    key: UUID,
    actor: UUID | None,
) -> None:
    if allocation.state != "HELD":
        raise CommandProblem(409, "CAPACITY_RECONCILIATION_REQUIRED")
    if row.held_orders < allocation.orders or row.held_item_units < allocation.item_units:
        raise CommandProblem(409, "CAPACITY_RECONCILIATION_REQUIRED")
    row.held_orders -= allocation.orders
    row.held_item_units -= allocation.item_units
    row.revision += 1
    allocation.state = "RELEASED"
    allocation.released_at = at
    _event(db, allocation, "release", key, actor)
    await db.flush()


async def commit_capacity(
    db: AsyncSession, allocation: CapacityAllocation, row: CapacityWindow, key: UUID
) -> None:
    if (
        allocation.state != "HELD"
        or row.status != "OPEN"
        or row.held_orders < allocation.orders
        or row.held_item_units < allocation.item_units
    ):
        raise CommandProblem(409, "CAPACITY_RECONCILIATION_REQUIRED")
    row.held_orders -= allocation.orders
    row.held_item_units -= allocation.item_units
    row.committed_orders += allocation.orders
    row.committed_item_units += allocation.item_units
    row.revision += 1
    allocation.state = "COMMITTED"
    _event(db, allocation, "commit", key, None)
    await db.flush()


async def release_committed_capacity(
    db: AsyncSession,
    allocation: CapacityAllocation,
    row: CapacityWindow,
    at: datetime,
    key: UUID,
    actor: UUID,
) -> None:
    if allocation.state != "COMMITTED":
        raise CommandProblem(409, "CAPACITY_RECONCILIATION_REQUIRED")
    if row.status != "OPEN" or row.ends_at <= at:
        return
    if row.committed_orders < allocation.orders or row.committed_item_units < allocation.item_units:
        raise CommandProblem(409, "CAPACITY_RECONCILIATION_REQUIRED")
    row.committed_orders -= allocation.orders
    row.committed_item_units -= allocation.item_units
    row.revision += 1
    allocation.state = "RELEASED"
    allocation.released_at = at
    _event(db, allocation, "release", key, actor)
    await db.flush()


async def consume_capacity(
    db: AsyncSession, allocation: CapacityAllocation, row: CapacityWindow, key: UUID, actor: UUID
) -> None:
    if (
        allocation.state != "COMMITTED"
        or row.status != "OPEN"
        or row.committed_orders < allocation.orders
        or row.committed_item_units < allocation.item_units
    ):
        raise CommandProblem(409, "CAPACITY_RECONCILIATION_REQUIRED")
    row.committed_orders -= allocation.orders
    row.committed_item_units -= allocation.item_units
    row.consumed_orders += allocation.orders
    row.consumed_item_units += allocation.item_units
    row.revision += 1
    allocation.state = "CONSUMED"
    _event(db, allocation, "consume", key, actor)
    await db.flush()


def _event(db: AsyncSession, row: CapacityAllocation, action: str, key: UUID, actor: UUID | None):
    record_event(
        db,
        action=f"delivery_capacity.allocation.{action}",
        outcome="SUCCESS",
        target_type="capacity_allocation",
        target_id=row.id,
        actor_user_id=actor,
        store_id=row.store_id,
        request_id=key,
        facts={"order_id": str(row.order_id), "window_id": str(row.window_id)},
    )


async def capacity_mismatches(db: AsyncSession, store_id: UUID) -> list[dict]:
    totals = (
        await db.execute(
            select(
                CapacityAllocation.window_id,
                CapacityAllocation.state,
                func.sum(CapacityAllocation.orders),
                func.sum(CapacityAllocation.item_units),
            )
            .where(CapacityAllocation.store_id == store_id, CapacityAllocation.state != "RELEASED")
            .group_by(CapacityAllocation.window_id, CapacityAllocation.state)
        )
    ).all()
    tracked = {(wid, state): (int(orders), int(units)) for wid, state, orders, units in totals}
    findings = []
    for window in await db.scalars(
        select(CapacityWindow).where(CapacityWindow.store_id == store_id)
    ):
        for state in ("held", "committed", "consumed"):
            actual = getattr(window, f"{state}_orders"), getattr(window, f"{state}_item_units")
            expected = tracked.get((window.id, state.upper()), (0, 0))
            if actual != expected:
                findings.append(
                    {
                        "window_id": str(window.id),
                        "state": state.upper(),
                        "actual": list(actual),
                        "allocations": list(expected),
                    }
                )
    return findings


async def assigned_window(db: AsyncSession, order_id: UUID) -> CapacityWindow | None:
    return await db.scalar(
        select(CapacityWindow)
        .join(CapacityAllocation, CapacityAllocation.window_id == CapacityWindow.id)
        .where(CapacityAllocation.order_id == order_id, CapacityAllocation.state != "RELEASED")
    )
