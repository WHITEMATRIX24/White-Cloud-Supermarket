from datetime import UTC, datetime
from typing import Annotated, Literal
from uuid import UUID, uuid4

from pydantic import AwareDatetime, BaseModel, ConfigDict, Field, StringConstraints
from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession

from app.core.problems import CommandProblem
from app.modules.audit.service import record_event
from app.modules.catalogue.locks import lock_sku
from app.modules.catalogue.models import Sku
from app.modules.ingestion.evidence import evidence_in_store
from app.modules.inventory import recovery
from app.modules.inventory.custody import (
    RELEASABLE_CAUSES,
    Custody,
    bin_transfer,
    block_units,
    lock_custody,
    record_movement,
)
from app.modules.inventory.exceptions import hold_outputs, record_safety_hold
from app.modules.inventory.integrity_models import (
    CountLine,
    CountSession,
    DamageObservation,
    InventoryRequest,
)
from app.modules.inventory.models import Lot

Reason = Annotated[str, StringConstraints(strip_whitespace=True, min_length=1, max_length=500)]
Units = Annotated[int, Field(strict=True, gt=0, le=1_000_000_000)]
Revision = Annotated[int, Field(strict=True, ge=1, le=2**63 - 1)]
Cause = Literal[
    "RECEIVING",
    "AUTHENTICITY_HOLD",
    "EXPIRY",
    "SHORT_SHELF_LIFE",
    "MISSING_EXPIRY",
    "DAMAGE",
    "RECALL",
    "RETURNED",
    "OTHER",
    "UNCLASSIFIED",
]
DisposalCause = Literal["DAMAGE", "EXPIRY", "SHORT_SHELF_LIFE", "RETURNED"]


class Body(BaseModel):
    model_config = ConfigDict(extra="forbid")


class Location(Body):
    lot_id: UUID
    bin_id: UUID


class CountCreate(Body):
    locations: list[Location] = Field(min_length=1, max_length=100)
    recount_of_id: UUID | None = None


class Observation(Body):
    line_id: UUID
    expected_revision: Revision
    quantity: int = Field(strict=True, ge=0, le=1_000_000_000)
    observed_at: AwareDatetime
    evidence_id: UUID | None = None
    remarks: Reason | None = None


class CountSubmit(Body):
    observations: list[Observation] = Field(min_length=1, max_length=100)


class Review(Body):
    action: Literal["accept", "recount"]
    reason: Reason


class AdjustmentCreate(Body):
    count_line_id: UUID
    expected_revision: Revision
    delta: int = Field(strict=True, ge=-1_000_000_000, le=1_000_000_000)
    reason: Reason
    evidence_id: UUID


class CustodyRequest(Location):
    quantity: Units
    expected_revision: Revision
    reason: Reason
    evidence_id: UUID


class DisposalCreate(CustodyRequest):
    cause: DisposalCause
    recover_lot_ids: list[UUID] | None = Field(default=None, min_length=1, max_length=20)


class DamageDisposalApproval(Body):
    expected_revision: Revision
    confirmed: Literal[True]


class DamageCreate(CustodyRequest):
    cause: Literal["DAMAGE", "RECALL", "OTHER"] = "DAMAGE"
    source_cause: Literal["RECEIVING", "AUTHENTICITY_HOLD"] | None = None


class Transfer(Location):
    destination_bin_id: UUID
    quantity: Units
    expected_revision: Revision
    cause: Cause | None = None
    reason: Reason


class Disposition(Body):
    action: Literal["approve", "reject"]
    expected_revision: Revision
    reason: Reason


async def count_session(
    db: AsyncSession, store_id: UUID, session_id: UUID, *, lock: bool = False
) -> CountSession:
    query = select(CountSession).where(
        CountSession.id == session_id, CountSession.store_id == store_id
    )
    row = await db.scalar(query.with_for_update() if lock else query)
    if row is None:
        raise CommandProblem(404, "COUNT_SESSION_NOT_FOUND")
    return row


async def count_lines(db: AsyncSession, session_id: UUID) -> list[CountLine]:
    return list(
        await db.scalars(
            select(CountLine)
            .where(CountLine.session_id == session_id)
            .order_by(CountLine.lot_id, CountLine.bin_id)
        )
    )


async def _count_inventory(
    db: AsyncSession, store_id: UUID, lot_ids: set[UUID]
) -> dict[UUID, Custody]:
    rows = (
        await db.execute(
            select(Lot.sku_id, Lot.id)
            .where(Lot.store_id == store_id, Lot.id.in_(lot_ids))
            .order_by(Lot.sku_id, Lot.id)
        )
    ).all()
    if len(rows) != len(lot_ids):
        raise CommandProblem(404, "LOT_NOT_FOUND")
    for sku_id in sorted({row.sku_id for row in rows}):
        await lock_sku(db, sku_id)
    return {row.id: await lock_custody(db, store_id, row.id, sku_locked=True) for row in rows}


async def require_countable(db: AsyncSession, records: dict[UUID, Custody]) -> None:
    for stock in records.values():
        if stock.lot.physical_on_hand == 0 and not await db.scalar(
            select(Sku.is_active).where(Sku.id == stock.lot.sku_id)
        ):
            raise CommandProblem(409, "RETIRED_STOCK_NOT_COUNTABLE")


async def create_count(
    db: AsyncSession, store_id: UUID, actor_id: UUID, key: UUID, body: CountCreate
) -> CountSession:
    locations = {(line.lot_id, line.bin_id) for line in body.locations}
    if len(locations) != len(body.locations):
        raise CommandProblem(422, "DUPLICATE_COUNT_LOCATION")
    if body.recount_of_id:
        prior = await count_session(db, store_id, body.recount_of_id, lock=True)
        prior_lines = await count_lines(db, prior.id)
        if prior.review_status == "REVIEWED":
            records = await _count_inventory(db, store_id, {line.lot_id for line in prior_lines})
            if not _stale(prior_lines, records):
                raise CommandProblem(409, "COUNT_RECOUNT_NOT_REQUIRED")
        elif prior.review_status not in {"STALE", "RECOUNT_REQUIRED"}:
            raise CommandProblem(409, "COUNT_RECOUNT_NOT_REQUIRED")
        if locations != {(x.lot_id, x.bin_id) for x in prior_lines}:
            raise CommandProblem(422, "COUNT_RECOUNT_SCOPE_MISMATCH")
    records = await _count_inventory(db, store_id, {lot_id for lot_id, _ in locations})
    await require_countable(db, records)
    session = CountSession(store_id=store_id, counter_id=actor_id, recount_of_id=body.recount_of_id)
    db.add(session)
    await db.flush()
    for lot_id, bin_id in sorted(locations):
        stock = records[lot_id]
        stock.validate()
        db.add(
            CountLine(
                session_id=session.id,
                store_id=store_id,
                lot_id=lot_id,
                bin_id=bin_id,
                expected=stock.location(bin_id).physical_on_hand,
                revision=stock.summary.version,
            )
        )
    _count_event(db, session, "create", actor_id, key)
    await db.flush()
    return session


async def submit_count(
    db: AsyncSession, session: CountSession, actor_id: UUID, key: UUID, body: CountSubmit
) -> None:
    if session.counter_id != actor_id:
        raise CommandProblem(403, "COUNT_AUTHOR_REQUIRED")
    if session.submitted_at is not None:
        raise CommandProblem(409, "COUNT_ALREADY_SUBMITTED")
    supplied = {line.line_id: line for line in body.observations}
    lines = await count_lines(db, session.id)
    if len(supplied) != len(body.observations) or supplied.keys() != {line.id for line in lines}:
        raise CommandProblem(422, "COUNT_OBSERVATION_SCOPE_MISMATCH")
    stocks = await _count_inventory(db, session.store_id, {line.lot_id for line in lines})
    await require_countable(db, stocks)
    now = datetime.now(UTC)
    for line in lines:
        observation = supplied[line.id]
        if observation.expected_revision != line.revision or observation.observed_at > now:
            raise CommandProblem(422, "INVALID_COUNT_OBSERVATION")
        if observation.quantity != line.expected and not (
            observation.evidence_id or observation.remarks
        ):
            raise CommandProblem(422, "COUNT_DISCREPANCY_CONTEXT_REQUIRED")
        if observation.evidence_id:
            await validate_evidence(db, session.store_id, observation.evidence_id)
        line.observed = observation.quantity
        line.discrepancy = observation.quantity - line.expected
        line.evidence_id = observation.evidence_id
        line.remarks = observation.remarks
        line.observed_at = observation.observed_at
    session.submitted_at = now
    session.review_status = "STALE" if _stale(lines, stocks) else "PENDING"
    _count_event(db, session, "submit", actor_id, key)
    await db.flush()


def _stale(lines: list[CountLine], stocks: dict[UUID, Custody]) -> bool:
    return any(line.revision != stocks[line.lot_id].summary.version for line in lines)


async def review_count(
    db: AsyncSession, session: CountSession, actor_id: UUID, key: UUID, body: Review
) -> None:
    if session.counter_id == actor_id:
        raise CommandProblem(403, "MAKER_CHECKER_VIOLATION")
    if session.review_status not in {"PENDING", "STALE"}:
        raise CommandProblem(409, "COUNT_NOT_REVIEWABLE")
    lines = await count_lines(db, session.id)
    stocks = await _count_inventory(db, session.store_id, {line.lot_id for line in lines})
    requires_recount = (
        body.action == "recount" or session.review_status == "STALE" or _stale(lines, stocks)
    )
    session.review_status = "RECOUNT_REQUIRED" if requires_recount else "REVIEWED"
    session.reviewer_id = actor_id
    session.review_reason = body.reason
    session.reviewed_at = datetime.now(UTC)
    _count_event(db, session, "review", actor_id, key)
    await db.flush()


def _count_event(
    db: AsyncSession, session: CountSession, action: str, actor_id: UUID, key: UUID
) -> None:
    record_event(
        db,
        action=f"inventory.count.{action}",
        outcome="SUCCESS",
        target_type="stock_count",
        target_id=session.id,
        actor_user_id=actor_id,
        store_id=session.store_id,
        request_id=key,
        facts={"state": session.review_status or "OPEN"},
    )


async def validate_evidence(db: AsyncSession, store_id: UUID, evidence_id: UUID) -> None:
    if not await evidence_in_store(db, store_id, evidence_id):
        raise CommandProblem(422, "INVALID_EVIDENCE")


async def _adjustment_source(
    db: AsyncSession, store_id: UUID, line_id: UUID
) -> tuple[CountLine, CountSession]:
    line = await db.get(CountLine, line_id)
    if line is None or line.store_id != store_id:
        raise CommandProblem(404, "COUNT_LINE_NOT_FOUND")
    session = await count_session(db, store_id, line.session_id, lock=True)
    if session.review_status != "REVIEWED":
        raise CommandProblem(409, "COUNT_REVIEW_REQUIRED")
    return line, session


async def request_adjustment(
    db: AsyncSession, store_id: UUID, actor_id: UUID, key: UUID, body: AdjustmentCreate
) -> InventoryRequest:
    if body.delta >= 0:
        raise CommandProblem(422, "POSITIVE_ADJUSTMENT_REQUIRES_RECEIVING")
    line, session = await _adjustment_source(db, store_id, body.count_line_id)
    if session.counter_id != actor_id:
        raise CommandProblem(403, "COUNT_AUTHOR_REQUIRED")
    if line.discrepancy != body.delta or line.revision != body.expected_revision:
        raise CommandProblem(409, "COUNT_DISCREPANCY_MISMATCH")
    active = await db.scalar(
        select(InventoryRequest.id).where(
            InventoryRequest.count_line_id == line.id,
            InventoryRequest.state.in_(["PENDING", "APPROVED"]),
        )
    )
    if active:
        raise CommandProblem(409, "ADJUSTMENT_ALREADY_REQUESTED")
    stock = await lock_custody(db, store_id, line.lot_id)
    stock.require_revision(line.revision)
    return await _create_request(
        db,
        stock,
        line.bin_id,
        actor_id,
        key,
        "ADJUSTMENT",
        -body.delta,
        body.reason,
        body.evidence_id,
        count_line_id=line.id,
    )


def pending_expiry_request(store_id, lot_id, bin_id):
    return select(InventoryRequest.id).where(
        InventoryRequest.store_id == store_id,
        InventoryRequest.lot_id == lot_id,
        InventoryRequest.bin_id == bin_id,
        InventoryRequest.cause == "EXPIRY",
        InventoryRequest.state == "PENDING",
    )


async def require_disposable(db, stock, cause):
    if not stock.lot.safety_hold:
        return
    if (
        cause == "EXPIRY"
        and stock.lot.assembly_id
        and await db.scalar(
            select(Lot.id).where(Lot.id == stock.lot.id, recovery.expiry_only_hold())
        )
    ):
        return
    raise CommandProblem(409, "STOCK_RECONCILIATION_REQUIRED")


async def request_disposal(
    db: AsyncSession, store_id: UUID, actor_id: UUID, key: UUID, body: DisposalCreate
) -> InventoryRequest:
    if body.cause == "RETURNED":
        raise CommandProblem(409, "USE_LINKED_CUSTOMER_RETURN_DISPOSAL")
    stock = await lock_custody(db, store_id, body.lot_id)
    stock.require_revision(body.expected_revision)
    if body.cause == "EXPIRY":
        await require_disposable(db, stock, body.cause)
        if await db.scalar(pending_expiry_request(store_id, body.lot_id, body.bin_id)):
            raise CommandProblem(409, "EXPIRY_DISPOSAL_PENDING")
    if body.cause == "DAMAGE" and await db.scalar(
        select(DamageObservation.id)
        .where(
            DamageObservation.store_id == store_id,
            DamageObservation.lot_id == body.lot_id,
            DamageObservation.bin_id == body.bin_id,
            DamageObservation.cause == "DAMAGE",
        )
        .limit(1)
    ):
        raise CommandProblem(409, "USE_LINKED_DAMAGE_DISPOSAL")
    _available_for_disposal(stock, body.bin_id, body.cause, body.quantity)
    lines = await recovery.plan(db, stock, actor_id, body) if body.recover_lot_ids else None
    request = await _create_request(
        db,
        stock,
        body.bin_id,
        actor_id,
        key,
        "DISPOSAL",
        body.quantity,
        body.reason,
        body.evidence_id,
        cause=body.cause,
    )
    request.recovery = lines
    return request


async def damage_record(db, store_id, observation_id, *, lock=False):
    query = select(DamageObservation).where(
        DamageObservation.id == observation_id, DamageObservation.store_id == store_id
    )
    report = await db.scalar(query.with_for_update() if lock else query)
    if report is None:
        raise CommandProblem(404, "DAMAGE_OBSERVATION_NOT_FOUND")
    return report


async def damage_disposal_status(db, report):
    return await db.scalar(
        select(InventoryRequest)
        .where(InventoryRequest.damage_observation_id == report.id)
        .order_by(InventoryRequest.created_at.desc(), InventoryRequest.id.desc())
        .limit(1)
    )


async def damage_disposal_blocker(db, report):
    if report.cause != "DAMAGE":
        return "Only DAMAGE observations support this disposal workflow."
    if report.deferred:
        return "Reconcile the deferred safety hold before requesting disposal."
    if await db.scalar(
        select(InventoryRequest.id)
        .where(
            InventoryRequest.lot_id == report.lot_id,
            InventoryRequest.state == "PENDING",
            InventoryRequest.store_id == report.store_id,
        )
        .limit(1)
    ):
        return "Another inventory request for this batch is pending. Resolve it first."
    if await db.scalar(
        select(InventoryRequest.id)
        .where(
            InventoryRequest.lot_id == report.lot_id,
            InventoryRequest.bin_id == report.bin_id,
            InventoryRequest.cause == "DAMAGE",
            InventoryRequest.damage_observation_id.is_(None),
            InventoryRequest.state == "APPROVED",
            InventoryRequest.decided_at >= report.created_at,
        )
        .limit(1)
    ):
        return "A previous unlinked disposal exists. Reconcile the stock before proceeding."
    return None


async def approve_damage_disposal(
    db: AsyncSession,
    store_id: UUID,
    observation_id: UUID,
    actor_id: UUID,
    key: UUID,
    body: DamageDisposalApproval,
) -> InventoryRequest:
    report = await damage_record(db, store_id, observation_id, lock=True)
    if report.actor_id == actor_id:
        raise CommandProblem(403, "MAKER_CHECKER_VIOLATION")
    stock = await lock_custody(db, store_id, report.lot_id)
    existing = await damage_disposal_status(db, report)
    if existing and existing.state in ("PENDING", "APPROVED"):
        raise CommandProblem(409, "DAMAGE_DISPOSAL_ALREADY_REQUESTED")
    blocker = await damage_disposal_blocker(db, report)
    if blocker:
        raise CommandProblem(409, "DAMAGE_DISPOSAL_NOT_AVAILABLE")
    stock.require_revision(body.expected_revision)
    if stock.lot.safety_hold:
        raise CommandProblem(409, "STOCK_RECONCILIATION_REQUIRED")
    _available_for_disposal(stock, report.bin_id, "DAMAGE", report.quantity)
    # The original damage observation is the maker's submission.
    # The acting manager materializes and approves it in one transaction.
    request = await _create_request(
        db,
        stock,
        report.bin_id,
        report.actor_id,
        key,
        "DISPOSAL",
        report.quantity,
        report.reason,
        report.evidence_id,
        cause="DAMAGE",
        damage_observation_id=report.id,
        audit_actor_id=actor_id,
    )
    await decide_request(
        db,
        request,
        actor_id,
        key,
        Disposition(
            action="approve",
            expected_revision=request.revision,
            reason="Reviewed original damage evidence and confirmed disposal.",
        ),
    )
    return request


async def _create_request(
    db: AsyncSession,
    stock: Custody,
    bin_id: UUID,
    actor_id: UUID,
    key: UUID,
    kind: str,
    quantity: int,
    reason: str,
    evidence_id: UUID,
    *,
    count_line_id: UUID | None = None,
    cause: str | None = None,
    damage_observation_id: UUID | None = None,
    audit_actor_id: UUID | None = None,
) -> InventoryRequest:
    await validate_evidence(db, stock.lot.store_id, evidence_id)
    request = InventoryRequest(
        store_id=stock.lot.store_id,
        lot_id=stock.lot.id,
        bin_id=bin_id,
        maker_id=actor_id,
        evidence_id=evidence_id,
        kind=kind,
        quantity=quantity,
        revision=stock.summary.version,
        reason=reason,
        count_line_id=count_line_id,
        damage_observation_id=damage_observation_id,
        cause=cause,
    )
    db.add(request)
    await db.flush()
    _request_event(db, request, audit_actor_id or actor_id, key, "request")
    return request


def _available_for_disposal(stock: Custody, bin_id: UUID, cause: str, qty: int) -> None:
    stock.require_unallocated()
    stock.validate()
    source = stock.holds.get((bin_id, cause))
    if source is None or source.quantity < qty:
        raise CommandProblem(409, "INSUFFICIENT_CUSTODY")


async def request_record(
    db: AsyncSession, store_id: UUID, request_id: UUID, *, lock: bool = False
) -> InventoryRequest:
    stmt = select(InventoryRequest).where(
        InventoryRequest.id == request_id, InventoryRequest.store_id == store_id
    )
    request = await db.scalar(stmt.with_for_update() if lock else stmt)
    if request is None:
        raise CommandProblem(404, "INVENTORY_REQUEST_NOT_FOUND")
    return request


async def decide_request(
    db: AsyncSession, request: InventoryRequest, actor_id: UUID, key: UUID, body: Disposition
) -> None:
    if request.maker_id == actor_id:
        raise CommandProblem(403, "MAKER_CHECKER_VIOLATION")
    if request.damage_observation_id:
        report = await damage_record(db, request.store_id, request.damage_observation_id)
        if report.actor_id == actor_id:
            raise CommandProblem(403, "MAKER_CHECKER_VIOLATION")
    if request.state != "PENDING" or request.revision != body.expected_revision:
        raise CommandProblem(409, "INVENTORY_REQUEST_REVISION_CONFLICT")
    if body.action == "approve":
        if request.count_line_id:
            line, session = await _adjustment_source(db, request.store_id, request.count_line_id)
            if session.counter_id == actor_id:
                raise CommandProblem(403, "MAKER_CHECKER_VIOLATION")
            if line.discrepancy != -request.quantity:
                raise CommandProblem(409, "COUNT_DISCREPANCY_MISMATCH")
        if request.recovery:
            await recovery.lock_pack(db, request)
        stock = await lock_custody(
            db, request.store_id, request.lot_id, sku_locked=bool(request.recovery)
        )
        stock.require_revision(request.revision)
        stock.require_unallocated()
        stock.validate()
        await require_disposable(db, stock, request.cause)
        row = stock.location(request.bin_id)
        before = stock.snapshot()
        if request.cause:
            _available_for_disposal(stock, request.bin_id, request.cause, request.quantity)
            stock.classify(db, row, request.cause, -request.quantity)
            stock.change(row, "blocked_on_hand", -request.quantity)
        else:
            if row.sellable_on_hand < request.quantity:
                raise CommandProblem(409, "INSUFFICIENT_CUSTODY")
            stock.change(row, "sellable_on_hand", -request.quantity)
        stock.change(row, "physical_on_hand", -request.quantity)
        await record_movement(
            db,
            stock,
            before,
            kind="DISMANTLE" if request.recovery else "WASTAGE" if request.cause else "ADJUSTMENT",
            reason=body.reason,
            request_id=key,
            operation_id=request.id,
            actor_id=actor_id,
            approval_actor_id=actor_id,
        )
        if request.recovery:
            await recovery.dismantle(db, stock, request, actor_id, key)
    request.state = "APPROVED" if body.action == "approve" else "REJECTED"
    request.reviewer_id = actor_id
    request.decision_reason = body.reason
    request.decided_at = datetime.now(UTC)
    _request_event(db, request, actor_id, key, "decide")
    await db.flush()


def _request_event(
    db: AsyncSession, request: InventoryRequest, actor_id: UUID, key: UUID, action: str
) -> None:
    record_event(
        db,
        action=f"inventory.{request.kind.lower()}.{action}",
        outcome="SUCCESS",
        target_type="inventory_request",
        target_id=request.id,
        actor_user_id=actor_id,
        store_id=request.store_id,
        request_id=key,
        facts={
            "state": request.state,
            "quantity": str(request.quantity),
            "maker_id": str(request.maker_id),
            "damage_observation_id": (
                str(request.damage_observation_id) if request.damage_observation_id else None
            ),
        },
    )


async def report_damage(
    db: AsyncSession, store_id: UUID, actor_id: UUID, key: UUID, body: DamageCreate
) -> DamageObservation:
    await validate_evidence(db, store_id, body.evidence_id)
    stock = await lock_custody(db, store_id, body.lot_id)
    stock.require_revision(body.expected_revision)
    row = stock.location(body.bin_id)
    allocated = bool(stock.lot.reserved or stock.lot.picked_for_orders)
    before = stock.snapshot()
    report = DamageObservation(
        id=uuid4(),
        store_id=store_id,
        lot_id=body.lot_id,
        bin_id=body.bin_id,
        cause=body.cause,
        quantity=body.quantity,
        revision=stock.summary.version,
        reason=body.reason,
        evidence_id=body.evidence_id,
        actor_id=actor_id,
        deferred=allocated,
        request_id=key,
    )
    db.add(report)
    deferred = allocated or stock.lot.safety_hold
    if deferred:
        if body.quantity > row.physical_on_hand:
            raise CommandProblem(409, "INSUFFICIENT_CUSTODY")
        report.deferred = True
        await record_safety_hold(
            db,
            stock.lot,
            body.cause,
            key,
            actor_id=actor_id,
            detail={"observation_id": str(report.id)},
        )
    else:
        stock.validate()
        if body.source_cause in RELEASABLE_CAUSES:
            source = stock.holds.get((row.bin_id, body.source_cause))
            if source is None or source.quantity < body.quantity:
                raise CommandProblem(409, "INSUFFICIENT_CUSTODY")
            stock.classify(db, row, body.source_cause, -body.quantity)
            stock.classify(db, row, body.cause, body.quantity)
        else:
            if row.sellable_on_hand < body.quantity:
                raise CommandProblem(409, "INSUFFICIENT_CUSTODY")
            block_units(db, stock, row, body.cause, body.quantity)
        await record_movement(
            db,
            stock,
            before,
            kind="QUARANTINE_HOLD",
            reason=body.reason,
            request_id=key,
            operation_id=report.id,
            actor_id=actor_id,
        )
    if not deferred:
        await hold_outputs(db, stock.lot, body.cause, key, actor_id)
    record_event(
        db,
        action="inventory.damage.observe",
        outcome="SUCCESS",
        target_type="lot",
        target_id=stock.lot.id,
        actor_user_id=actor_id,
        store_id=store_id,
        request_id=key,
        facts={"observation_id": str(report.id), "deferred": report.deferred, "cause": body.cause},
    )
    await db.flush()
    return report


async def transfer(
    db: AsyncSession, store_id: UUID, actor_id: UUID, key: UUID, body: Transfer
) -> UUID:
    if body.bin_id == body.destination_bin_id:
        raise CommandProblem(422, "BIN_DESTINATION_MUST_DIFFER")
    stock = await lock_custody(db, store_id, body.lot_id)
    stock.require_revision(body.expected_revision)
    before = stock.snapshot()
    await bin_transfer(db, stock, body.bin_id, body.destination_bin_id, body.quantity, body.cause)
    return await record_movement(
        db,
        stock,
        before,
        kind="BIN_MOVE",
        reason=body.reason,
        request_id=key,
        operation_id=uuid4(),
        actor_id=actor_id,
    )
