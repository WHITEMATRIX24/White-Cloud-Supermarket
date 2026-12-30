"""Dismantle expired store assemblies using the recorded inputs, never today's recipe."""

from datetime import UTC, date, datetime
from typing import Literal
from uuid import UUID, uuid4

from pydantic import BaseModel, ConfigDict, Field
from sqlalchemy import select

from app.core.config import settings
from app.core.problems import CommandProblem
from app.modules.audit.service import record_event
from app.modules.authenticity.service import released_lot_ids
from app.modules.catalogue.receiving import is_active_supplier
from app.modules.catalogue.versions import inventory_product_names
from app.modules.ingestion.evidence import evidence_for_store
from app.modules.inventory.assembly import local_only, source_is_safe
from app.modules.inventory.custody import lock_custody, record_movement
from app.modules.inventory.expiry import assess_expiry
from app.modules.inventory.integrity_models import InventoryException
from app.modules.inventory.models import AssemblyBatch, AssemblyInput, Bin, Lot, StockReceipt
from app.modules.inventory.reservations import lock_reservation_skus
from app.modules.platform.stores import store_timezone


class Component(BaseModel):
    lot_id: UUID
    bin_id: UUID
    bin_code: str
    name: str
    batch: str
    expiry: date | None
    per_pack: int
    eligible: bool


class Line(Component):
    quantity: int
    state: Literal["DISCARD", "RECOVER", "BLOCKED", "WASTED", "RELEASED"]
    verified_by: UUID | None = None
    verified_at: datetime | None = None
    note: str | None = None


class Verification(BaseModel):
    model_config = ConfigDict(extra="forbid", str_strip_whitespace=True)
    action: Literal["release", "discard"]
    confirmed: Literal[True]
    reason: str = Field(min_length=1, max_length=500)


def expiry_only_hold():
    # Only expired assembly stock may be removed under a linked expiry hold.
    # No hold is cleared, and other active safety exceptions still stop the operation.
    issue = InventoryException
    held = select(issue.id).where(
        issue.store_id == Lot.store_id,
        issue.lot_id == Lot.id,
        issue.code == "SAFETY_HOLD_RECONCILIATION_REQUIRED",
        issue.resolved_at.is_(None),
    )
    expiry = (issue.details["cause"].astext == "ASSEMBLY_SOURCE") & (
        issue.details["source_cause"].astext == "EXPIRY"
    )
    return (
        Lot.assembly_id.is_not(None)
        & (Lot.status == "EXPIRED")
        & held.where(expiry).exists()
        & ~held.where(expiry.is_not(True)).exists()
    )


async def contents(db, store_id, assembly_ids):
    if not assembly_ids or settings.app_env not in {"test", "local"}:
        return {}
    rows = (
        await db.execute(
            select(AssemblyInput, AssemblyBatch, Lot, Bin)
            .join_from(AssemblyInput, AssemblyBatch, AssemblyInput.assembly_id == AssemblyBatch.id)
            .join_from(AssemblyInput, Lot, Lot.id == AssemblyInput.lot_id)
            .join_from(AssemblyInput, Bin, Bin.id == AssemblyInput.bin_id)
            .where(
                AssemblyBatch.id.in_(assembly_ids),
                AssemblyBatch.store_id == store_id,
                AssemblyBatch.reversed_at.is_(None),
                Lot.store_id == store_id,
                Bin.store_id == store_id,
            )
            .order_by(AssemblyInput.lot_id)
        )
    ).all()
    names, _ = await inventory_product_names(
        db, {lot.product_version_id for _, _, lot, _ in rows}, set()
    )
    released = await released_lot_ids(db, [lot.id for _, _, lot, _ in rows])
    tz = await store_timezone(db, store_id)
    now = datetime.now(UTC)
    result = {}
    for item, batch, lot, bin_row in rows:
        if item.quantity % batch.quantity:
            raise CommandProblem(409, "INVALID_ASSEMBLY_LINEAGE")
        eligible = (
            lot.status == "LIVE"
            and not lot.safety_hold
            and bin_row.is_active
            and lot.id in released
            and lot.stock_receipt_id is not None
            and await assess_expiry(db, lot, now, tz) in {"CURRENT", "NEAR_EXPIRY"}
        )
        result.setdefault(batch.id, []).append(
            Component(
                lot_id=lot.id,
                bin_id=item.bin_id,
                bin_code=bin_row.code,
                name=names[lot.product_version_id],
                batch=lot.batch_no,
                expiry=lot.expires_on,
                per_pack=item.quantity // batch.quantity,
                eligible=eligible,
            )
        )
    return result


async def plan(db, stock, actor, body):
    local_only()
    output = stock.lot
    if body.cause != "EXPIRY" or not output.assembly_id or output.status != "EXPIRED":
        raise CommandProblem(409, "EXPIRED_ASSEMBLY_REQUIRED")
    photo = await evidence_for_store(db, output.store_id, body.evidence_id)
    if (
        not photo
        or photo.category != "LOT"
        or photo.uploaded_by != actor
        or not photo.content_type.startswith("image/")
    ):
        raise CommandProblem(422, "RECOVERY_PHOTO_REQUIRED")
    parts = (await contents(db, output.store_id, [output.assembly_id])).get(output.assembly_id, [])
    selected = set(body.recover_lot_ids)
    if (
        not selected
        or len(selected) != len(body.recover_lot_ids)
        or not selected.issubset({p.lot_id for p in parts if p.eligible})
        or len({p.lot_id for p in parts}) != len(parts)
    ):
        raise CommandProblem(409, "RECOVERY_COMPONENT_UNAVAILABLE")
    return [
        Line(
            **p.model_dump(),
            quantity=p.per_pack * body.quantity,
            state="RECOVER" if p.lot_id in selected else "DISCARD",
        ).model_dump(mode="json")
        for p in parts
    ]


async def lock_pack(db, request):
    local_only()
    ids = {UUID(line["lot_id"]) for line in request.recovery} | {request.lot_id}
    skus = list(
        await db.scalars(
            select(Lot.sku_id).where(Lot.store_id == request.store_id, Lot.id.in_(ids))
        )
    )
    if len(set(skus)) != len(ids):
        raise CommandProblem(409, "INVALID_ASSEMBLY_LINEAGE")
    await lock_reservation_skus(db, skus)


async def check_source(db, stock, part, actor=None):
    lot = stock.lot
    await source_is_safe(
        db, stock, lot.store_id, datetime.now(UTC), await store_timezone(db, lot.store_id)
    )
    receipt = await db.get(StockReceipt, lot.stock_receipt_id) if lot.stock_receipt_id else None
    if not receipt or not await is_active_supplier(db, receipt.supplier_id):
        raise CommandProblem(409, "ASSEMBLY_SOURCE_SUPPLIER")
    if actor == receipt.received_by:
        raise CommandProblem(403, "MAKER_CHECKER_VIOLATION")
    location = await db.get(Bin, part.bin_id)
    if not location or not location.is_active or lot.expires_on != part.expiry:
        raise CommandProblem(409, "RECOVERY_COMPONENT_UNAVAILABLE")


async def dismantle(db, output, request, actor, key):
    batch = await db.get(AssemblyBatch, output.lot.assembly_id)
    if (
        not batch
        or batch.reversed_at
        or batch.store_id != request.store_id
        or output.lot.status != "EXPIRED"
    ):
        raise CommandProblem(409, "EXPIRED_ASSEMBLY_REQUIRED")
    parts = [Line.model_validate(p) for p in request.recovery]
    inputs = list(
        await db.scalars(select(AssemblyInput).where(AssemblyInput.assembly_id == batch.id))
    )
    if len(inputs) != len(parts) or {
        (i.lot_id, i.bin_id, i.quantity * request.quantity) for i in inputs
    } != {(p.lot_id, p.bin_id, p.quantity * batch.quantity) for p in parts}:
        raise CommandProblem(409, "INVALID_ASSEMBLY_LINEAGE")
    for index, part in enumerate(parts):
        stock = await lock_custody(db, request.store_id, part.lot_id, sku_locked=True)
        stock.validate()
        if part.state == "RECOVER":
            await check_source(db, stock, part)
        row = stock.location(part.bin_id)
        before = stock.snapshot()
        stock.change(row, "physical_on_hand", part.quantity)
        stock.change(row, "blocked_on_hand", part.quantity)
        stock.classify(db, row, "RECOVERY", part.quantity)
        await record_movement(
            db,
            stock,
            before,
            kind="DISMANTLE_INPUT",
            reason=request.reason,
            request_id=key,
            operation_id=request.id,
            sequence=2 + index * 2,
            actor_id=actor,
            approval_actor_id=actor,
        )
        if part.state == "DISCARD":
            await finish(
                db,
                stock,
                part,
                False,
                actor,
                key,
                request.id,
                3 + index * 2,
                request.decision_reason or request.reason,
            )
        else:
            part.state = "BLOCKED"
    request.recovery = [p.model_dump(mode="json") for p in parts]


async def finish(db, stock, part, release, actor, key, operation, sequence, reason):
    row = stock.location(part.bin_id)
    hold = stock.holds.get((row.bin_id, "RECOVERY"))
    if not hold or hold.quantity < part.quantity:
        raise CommandProblem(409, "RECOVERY_STOCK_MISSING")
    before = stock.snapshot()
    stock.classify(db, row, "RECOVERY", -part.quantity)
    stock.change(row, "blocked_on_hand", -part.quantity)
    if release:
        stock.change(row, "sellable_on_hand", part.quantity)
        part.state = "RELEASED"
    else:
        stock.change(row, "physical_on_hand", -part.quantity)
        part.state = "WASTED"
    await record_movement(
        db,
        stock,
        before,
        kind="RECOVERY_RELEASE" if release else "WASTAGE",
        reason=reason,
        request_id=key,
        operation_id=operation,
        sequence=sequence,
        actor_id=actor,
        approval_actor_id=actor,
    )


async def verify(db, request, lot_id, actor, key, body):
    local_only()
    if request.state != "APPROVED" or not request.recovery:
        raise CommandProblem(409, "RECOVERY_NOT_APPROVED")
    if actor == request.maker_id:
        raise CommandProblem(403, "MAKER_CHECKER_VIOLATION")
    parts = [Line.model_validate(p) for p in request.recovery]
    part = next((p for p in parts if p.lot_id == lot_id and p.state == "BLOCKED"), None)
    if not part:
        raise CommandProblem(409, "RECOVERY_NOT_PENDING")
    if body.action == "release":
        await lock_pack(db, request)
        output = await lock_custody(db, request.store_id, request.lot_id, sku_locked=True)
        batch = await db.get(AssemblyBatch, output.lot.assembly_id)
        if batch.actor_id == actor:
            raise CommandProblem(403, "MAKER_CHECKER_VIOLATION")
        if output.lot.safety_hold and not await db.scalar(
            select(Lot.id).where(Lot.id == output.lot.id, expiry_only_hold())
        ):
            raise CommandProblem(409, "STOCK_RECONCILIATION_REQUIRED")
    stock = await lock_custody(db, request.store_id, lot_id, sku_locked=body.action == "release")
    stock.validate()
    if body.action == "release":
        await check_source(db, stock, part, actor)
    operation = uuid4()
    await finish(db, stock, part, body.action == "release", actor, key, operation, 1, body.reason)
    record_event(
        db,
        action="inventory.recovery.verify",
        outcome="SUCCESS",
        target_type="inventory_request",
        target_id=request.id,
        actor_user_id=actor,
        store_id=request.store_id,
        request_id=key,
        facts={
            "operation_id": str(operation),
            "lot_id": str(lot_id),
            "state": part.state,
            "quantity": part.quantity,
        },
    )
    part.verified_by = actor
    part.verified_at = datetime.now(UTC)
    part.note = body.reason
    request.recovery = [p.model_dump(mode="json") for p in parts]
    await db.flush()
