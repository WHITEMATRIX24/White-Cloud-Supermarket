from datetime import UTC, date, datetime
from typing import Literal
from uuid import UUID, uuid4

from pydantic import BaseModel, ConfigDict, Field
from sqlalchemy import select
from sqlalchemy.dialects.postgresql import insert
from sqlalchemy.ext.asyncio import AsyncSession

from app.core.config import settings
from app.core.problems import CommandProblem
from app.modules.authenticity.service import lot_decision, released_lot_ids
from app.modules.catalogue.combo_recipes import assembly_recipe
from app.modules.inventory.custody import lock_custody, record_movement
from app.modules.inventory.expiry import assess_expiry
from app.modules.inventory.models import AssemblyBatch, AssemblyInput, Bin, Lot, StoreInventory
from app.modules.inventory.reservations import lock_reservation_skus
from app.modules.platform.stores import store_timezone


class Source(BaseModel):
    model_config = ConfigDict(extra="forbid")
    lot_id: UUID
    bin_id: UUID


class Assemble(BaseModel):
    model_config = ConfigDict(extra="forbid")
    product_version_id: UUID
    destination_bin_id: UUID
    quantity: int = Field(strict=True, ge=1, le=100)
    sources: list[Source] = Field(min_length=1, max_length=20)


class ReverseAssembly(BaseModel):
    model_config = ConfigDict(extra="forbid")
    confirmed_intact: Literal[True]


class AssemblyView(BaseModel):
    assembly_id: UUID
    lot_id: UUID
    quantity: int
    state: Literal["BLOCKED", "REVERSED"]


def local_only():
    if settings.app_env not in {"local", "test"}:
        raise CommandProblem(403, "ASSEMBLY_PILOT_DISABLED")


async def source_is_safe(db, stock, store_id, now, timezone):
    if stock.lot.store_id != store_id or stock.lot.status != "LIVE" or stock.lot.safety_hold:
        raise CommandProblem(409, "ASSEMBLY_SOURCE_UNSAFE")
    if stock.lot.id not in await released_lot_ids(db, [stock.lot.id]):
        raise CommandProblem(409, "ASSEMBLY_SOURCE_UNVERIFIED")
    if await assess_expiry(db, stock.lot, now, timezone, lock=True) not in {
        "CURRENT",
        "NEAR_EXPIRY",
    }:
        raise CommandProblem(409, "ASSEMBLY_SOURCE_EXPIRY")
    stock.validate()


async def assemble(
    db: AsyncSession, store_id: UUID, actor: UUID, key: UUID, body: Assemble
) -> AssemblyView:
    local_only()
    version, recipe = await assembly_recipe(db, store_id, body.product_version_id)
    ids = {source.lot_id for source in body.sources}
    if len(ids) != len(body.sources):
        raise CommandProblem(422, "ASSEMBLY_DUPLICATE_SOURCE")
    lots = list(await db.scalars(select(Lot).where(Lot.id.in_(ids), Lot.store_id == store_id)))
    if (
        len(lots) != len(ids)
        or len(lots) != len(recipe)
        or {lot.sku_id for lot in lots} != set(recipe)
    ):
        raise CommandProblem(422, "ASSEMBLY_RECIPE_SOURCE_MISMATCH")
    await lock_reservation_skus(db, [version.sku_id, *recipe])
    version, recipe = await assembly_recipe(db, store_id, body.product_version_id)
    if {lot.sku_id for lot in lots} != set(recipe):
        raise CommandProblem(409, "ASSEMBLY_RECIPE_CHANGED")
    source_bins = {source.lot_id: source.bin_id for source in body.sources}
    bin_ids = set(source_bins.values()) | {body.destination_bin_id}
    active = set(
        await db.scalars(
            select(Bin.id).where(Bin.id.in_(bin_ids), Bin.store_id == store_id, Bin.is_active)
        )
    )
    if active != bin_ids:
        raise CommandProblem(404, "BIN_NOT_FOUND")
    tz = await store_timezone(db, store_id)
    now = datetime.now(UTC)
    stocks = []
    for lot in sorted(lots, key=lambda row: (row.sku_id, row.id)):
        stock = await lock_custody(db, store_id, lot.id, sku_locked=True)
        await source_is_safe(db, stock, store_id, now, tz)
        row = stock.location(source_bins[lot.id])
        qty = recipe[lot.sku_id] * body.quantity
        if row.sellable_on_hand - row.reserved < qty:
            raise CommandProblem(409, "ASSEMBLY_STOCK_UNAVAILABLE")
        stocks.append((stock, row, qty))
    batch = AssemblyBatch(id=uuid4(), store_id=store_id, actor_id=actor, quantity=body.quantity)
    db.add(batch)
    await db.flush()
    for seq, (stock, row, qty) in enumerate(stocks, 1):
        before = stock.snapshot()
        stock.change(row, "physical_on_hand", -qty)
        stock.change(row, "sellable_on_hand", -qty)
        await record_movement(
            db,
            stock,
            before,
            kind="ASSEMBLY_CONSUME",
            reason="ASSEMBLY",
            request_id=key,
            operation_id=batch.id,
            actor_id=actor,
            sequence=seq,
        )
        db.add(
            AssemblyInput(
                assembly_id=batch.id,
                lot_id=stock.lot.id,
                bin_id=row.bin_id,
                store_id=store_id,
                quantity=qty,
            )
        )
    await db.execute(
        insert(StoreInventory)
        .values(store_id=store_id, sku_id=version.sku_id)
        .on_conflict_do_nothing()
    )
    lot = Lot(
        id=uuid4(),
        assembly_id=batch.id,
        stock_receipt_id=None,
        line_number=1,
        store_id=store_id,
        sku_id=version.sku_id,
        bin_id=body.destination_bin_id,
        product_version_id=version.id,
        label_version_id=version.label_version_id,
        batch_no="ASM-" + batch.id.hex.upper(),
        expires_on=min((s.lot.expires_on for s, _, _ in stocks if s.lot.expires_on), default=None),
        pack_mrp_paise=version.mrp_paise,
        physical_on_hand=0,
        blocked_on_hand=0,
        status="PENDING",
        blocked_cause="NONE",
    )
    db.add(lot)
    await db.flush()
    # Start at zero so the output movement records the exact increase in all counters.
    from app.modules.inventory.integrity_models import LotBinBalance

    db.add(LotBinBalance(lot_id=lot.id, bin_id=lot.bin_id, store_id=store_id))
    await db.flush()
    output = await lock_custody(db, store_id, lot.id, sku_locked=True)
    before = output.snapshot()
    row = output.location(lot.bin_id)
    output.change(row, "physical_on_hand", body.quantity)
    output.change(row, "blocked_on_hand", body.quantity)
    output.classify(db, row, "AUTHENTICITY_HOLD", body.quantity)
    await record_movement(
        db,
        output,
        before,
        kind="ASSEMBLY_OUTPUT",
        reason="PENDING_TRACEABILITY_REVIEW",
        request_id=key,
        operation_id=batch.id,
        actor_id=actor,
        sequence=len(stocks) + 1,
    )
    return AssemblyView(
        assembly_id=batch.id, lot_id=lot.id, quantity=body.quantity, state="BLOCKED"
    )


async def reverse(
    db: AsyncSession,
    store_id: UUID,
    actor: UUID,
    key: UUID,
    assembly_id: UUID,
    body: ReverseAssembly,
) -> AssemblyView:
    local_only()
    batch = await db.scalar(
        select(AssemblyBatch)
        .where(AssemblyBatch.id == assembly_id, AssemblyBatch.store_id == store_id)
        .with_for_update()
    )
    if batch is None:
        raise CommandProblem(404, "ASSEMBLY_NOT_FOUND")
    if batch.reversed_at is not None:
        raise CommandProblem(409, "ASSEMBLY_ALREADY_REVERSED")
    lot = await db.scalar(select(Lot).where(Lot.assembly_id == batch.id, Lot.store_id == store_id))
    inputs = list(
        await db.scalars(select(AssemblyInput).where(AssemblyInput.assembly_id == batch.id))
    )
    source_lots = list(
        await db.scalars(select(Lot).where(Lot.id.in_([row.lot_id for row in inputs])))
    )
    await lock_reservation_skus(db, [lot.sku_id, *(row.sku_id for row in source_lots)])
    output = await lock_custody(db, store_id, lot.id, sku_locked=True)
    output.validate()
    if await lot_decision(db, lot.id) is not None:
        raise CommandProblem(409, "ASSEMBLY_NOT_REVERSIBLE")
    row = output.location(lot.bin_id)
    if (
        output.lot.status != "PENDING"
        or output.lot.safety_hold
        or output.lot.physical_on_hand != batch.quantity
        or row.blocked_on_hand != batch.quantity
        or output.lot.reserved
        or output.lot.picked_for_orders
        or output.holds.get((row.bin_id, "AUTHENTICITY_HOLD")) is None
        or output.holds[(row.bin_id, "AUTHENTICITY_HOLD")].quantity != batch.quantity
    ):
        raise CommandProblem(409, "ASSEMBLY_NOT_REVERSIBLE")
    now = datetime.now(UTC)
    tz = await store_timezone(db, store_id)
    stocks = []
    for item in sorted(inputs, key=lambda i: i.lot_id):
        stock = await lock_custody(db, store_id, item.lot_id, sku_locked=True)
        await source_is_safe(db, stock, store_id, now, tz)
        if not await db.scalar(
            select(Bin.id).where(Bin.id == item.bin_id, Bin.store_id == store_id, Bin.is_active)
        ):
            raise CommandProblem(409, "ASSEMBLY_SOURCE_BIN_INACTIVE")
        stocks.append((stock, stock.location(item.bin_id), item.quantity))
    op_id = uuid4()
    before = output.snapshot()
    output.classify(db, row, "AUTHENTICITY_HOLD", -batch.quantity)
    output.change(row, "physical_on_hand", -batch.quantity)
    output.change(row, "blocked_on_hand", -batch.quantity)
    output.lot.status = "REJECTED"
    await record_movement(
        db,
        output,
        before,
        kind="DISASSEMBLY_CONSUME",
        reason="INTACT_PACK_REVERSAL",
        request_id=key,
        operation_id=op_id,
        actor_id=actor,
    )
    for seq, (stock, row, qty) in enumerate(stocks, 2):
        before = stock.snapshot()
        stock.change(row, "physical_on_hand", qty)
        stock.change(row, "sellable_on_hand", qty)
        await record_movement(
            db,
            stock,
            before,
            kind="DISASSEMBLY_RESTORE",
            reason="INTACT_PACK_REVERSAL",
            request_id=key,
            operation_id=op_id,
            actor_id=actor,
            sequence=seq,
        )
    batch.reversed_at = now
    await db.flush()
    return AssemblyView(
        assembly_id=batch.id, lot_id=lot.id, quantity=batch.quantity, state="REVERSED"
    )


class AssemblySourceReview(BaseModel):
    product_version_id: UUID
    name: str = ""
    batch_no: str
    quantity: int
    expires_on: date | None
    expiry_state: str
    available_for_review: bool


class AssemblyReview(BaseModel):
    assembly_id: UUID
    quantity: int
    independent_reviewer: bool
    expiry_state: str
    sources: list[AssemblySourceReview]
    blocked: list[str]


async def assembly_review(db, lot, actor_id):
    if lot.assembly_id is None:
        return None
    batch = await db.get(AssemblyBatch, lot.assembly_id)
    if not batch or batch.store_id != lot.store_id:
        raise CommandProblem(409, "ASSEMBLY_UNAVAILABLE")
    tz = await store_timezone(db, lot.store_id)
    now = datetime.now(UTC)
    expiry = await assess_expiry(db, lot, now, tz)
    rows = (
        await db.execute(
            select(AssemblyInput, Lot)
            .join(Lot, Lot.id == AssemblyInput.lot_id)
            .where(
                AssemblyInput.assembly_id == batch.id,
                AssemblyInput.store_id == lot.store_id,
                Lot.store_id == lot.store_id,
            )
            .order_by(Lot.id)
        )
    ).all()
    blocked = []
    if actor_id == batch.actor_id:
        blocked.append("A different manager must inspect and release this pack.")
    if batch.reversed_at or lot.safety_hold or batch.quantity != lot.physical_on_hand:
        blocked.append("Assembly reversed, on safety hold or no longer intact.")
    if expiry not in {"CURRENT", "NEAR_EXPIRY"}:
        blocked.append("The pack does not meet the shelf life requirement.")
    if not rows:
        blocked.append("Component records are missing.")
    released = await released_lot_ids(db, [source.id for _, source in rows]) if rows else set()
    sources = []
    for item, source in rows:
        state = await assess_expiry(db, source, now, tz)
        safe = (
            source.id in released
            and source.status == "LIVE"
            and not source.safety_hold
            and state in {"CURRENT", "NEAR_EXPIRY"}
            and (
                not source.expires_on
                or bool(lot.expires_on and lot.expires_on <= source.expires_on)
            )
        )
        if not safe:
            blocked.append(f"Check release status, safety and dates for {source.batch_no}.")
        sources.append(
            AssemblySourceReview(
                product_version_id=source.product_version_id,
                batch_no=source.batch_no,
                quantity=item.quantity,
                expires_on=source.expires_on,
                expiry_state=state,
                available_for_review=safe,
            )
        )
    return AssemblyReview(
        assembly_id=batch.id,
        quantity=batch.quantity,
        independent_reviewer=actor_id != batch.actor_id,
        expiry_state=expiry,
        sources=sources,
        blocked=blocked,
    )


async def validate_output(db, lot, actor_id):
    from app.modules.catalogue.receiving import is_active_supplier
    from app.modules.inventory.models import StockReceipt

    local_only()
    batch = await db.get(AssemblyBatch, lot.assembly_id)
    if not batch or batch.reversed_at or batch.store_id != lot.store_id or lot.safety_hold:
        raise CommandProblem(409, "ASSEMBLY_UNAVAILABLE")
    if actor_id == batch.actor_id:
        raise CommandProblem(403, "MAKER_CHECKER_VIOLATION")
    version, recipe = await assembly_recipe(db, lot.store_id, lot.product_version_id)
    if version.sku_id != lot.sku_id or lot.physical_on_hand != batch.quantity:
        raise CommandProblem(409, "ASSEMBLY_NOT_INTACT")
    inputs = list(
        await db.scalars(
            select(AssemblyInput)
            .where(AssemblyInput.assembly_id == batch.id)
            .order_by(AssemblyInput.lot_id)
        )
    )
    tz = await store_timezone(db, lot.store_id)
    now = datetime.now(UTC)
    if await assess_expiry(db, lot, now, tz, lock=True) not in {"CURRENT", "NEAR_EXPIRY"}:
        raise CommandProblem(409, "ASSEMBLY_OUTPUT_EXPIRY")
    seen = {}
    for item in inputs:
        stock = await lock_custody(db, lot.store_id, item.lot_id)
        await source_is_safe(db, stock, lot.store_id, now, tz)
        source = stock.lot
        receipt = (
            await db.get(StockReceipt, source.stock_receipt_id) if source.stock_receipt_id else None
        )
        if not receipt or not await is_active_supplier(db, receipt.supplier_id):
            raise CommandProblem(409, "ASSEMBLY_SOURCE_SUPPLIER")
        if source.expires_on and (not lot.expires_on or lot.expires_on > source.expires_on):
            raise CommandProblem(409, "ASSEMBLY_SOURCE_EXPIRY")
        seen[source.sku_id] = item.quantity
    if len(inputs) != len(recipe) or seen != {k: v * batch.quantity for k, v in recipe.items()}:
        raise CommandProblem(409, "ASSEMBLY_RECIPE_CHANGED")
