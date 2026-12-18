from datetime import date, datetime, timedelta
from typing import Literal
from uuid import UUID, uuid4

from sqlalchemy import or_, select
from sqlalchemy.ext.asyncio import AsyncSession

from app.core.problems import CommandProblem
from app.modules.catalogue.versions import minimum_expiry, shelf_life_policy, store_date
from app.modules.inventory.custody import (
    RELEASABLE_CAUSES,
    block_units,
    lock_custody,
    record_movement,
)
from app.modules.inventory.exceptions import hold_outputs, record_safety_hold
from app.modules.inventory.models import Lot

ExpiryState = Literal["EXPIRY", "SHORT_SHELF_LIFE", "MISSING_EXPIRY", "NEAR_EXPIRY", "CURRENT"]


def expiry_state(
    expires_on: date | None,
    *,
    today: date,
    earliest: date,
    required: bool,
    near_days: int = 7,
) -> ExpiryState:
    if expires_on is None:
        return "MISSING_EXPIRY" if required else "CURRENT"
    if expires_on <= today:
        return "EXPIRY"
    if expires_on < earliest:
        return "SHORT_SHELF_LIFE"
    return "NEAR_EXPIRY" if expires_on <= today + timedelta(days=near_days) else "CURRENT"


async def assess_expiry(
    db: AsyncSession,
    lot: Lot,
    at: datetime,
    timezone: str,
    *,
    lock: bool = False,
    near_days: int = 7,
) -> ExpiryState:
    today = store_date(at, timezone)
    policy, packaged_food = await shelf_life_policy(
        db, lot.product_version_id, lot.label_version_id, lock=lock
    )
    return expiry_state(
        lot.expires_on,
        today=today,
        earliest=minimum_expiry(at, timezone, policy) if policy else today + timedelta(days=1),
        required=packaged_food or bool(policy and policy.expiry_required),
        near_days=near_days,
    )


async def expiry_candidates(db: AsyncSession, store_id: UUID, at: datetime, timezone: str):
    today = store_date(at, timezone)
    return list(
        await db.scalars(
            select(Lot.id)
            .where(
                Lot.store_id == store_id,
                or_(
                    Lot.sellable_on_hand > 0,
                    Lot.picked_for_orders > 0,
                    (Lot.blocked_on_hand > 0)
                    & (Lot.expires_on <= today)
                    & (Lot.status != "EXPIRED"),
                ),
            )
            .order_by(Lot.sku_id, Lot.id)
        )
    )


async def process_expiry(
    db: AsyncSession, store_id: UUID, lot_id: UUID, at: datetime, timezone: str, key: UUID
) -> bool:
    stock = await lock_custody(db, store_id, lot_id)
    lot = stock.lot
    cause = await assess_expiry(db, lot, at, timezone, lock=True)
    if cause in {"CURRENT", "NEAR_EXPIRY"}:
        return False
    if lot.reserved or lot.picked_for_orders:
        await record_safety_hold(db, lot, cause, key)
        return False
    try:
        stock.validate()
    except CommandProblem:
        await record_safety_hold(db, lot, cause, key, detail={"cause_detail": "CUSTODY_MISMATCH"})
        return False
    await hold_outputs(db, lot, cause, key)
    before = stock.snapshot()
    for row in stock.bins.values():
        if row.sellable_on_hand:
            block_units(db, stock, row, cause, row.sellable_on_hand)
    if cause == "EXPIRY":
        for hold in list(stock.holds.values()):
            if hold.cause in (*RELEASABLE_CAUSES, "SHORT_SHELF_LIFE"):
                row = stock.location(hold.bin_id)
                qty = hold.quantity
                stock.classify(db, row, hold.cause, -qty)
                stock.classify(db, row, cause, qty)
        if lot.status != "REJECTED":
            lot.status = "EXPIRED"
    elif lot.status == "LIVE":
        lot.status = "HELD"
    if stock.snapshot()["blocked"] == before["blocked"]:
        return False
    await record_movement(
        db,
        stock,
        before,
        kind="QUARANTINE_HOLD",
        reason=cause,
        request_id=key,
        operation_id=uuid4(),
        actor_id=None,
    )
    return True
