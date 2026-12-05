from collections.abc import Awaitable, Callable
from datetime import UTC, date, datetime, timedelta
from typing import Annotated, Literal
from uuid import UUID

from fastapi import APIRouter, Query
from pydantic import BaseModel, ConfigDict, computed_field
from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession

from app.core.config import settings
from app.core.problems import CommandProblem
from app.modules.audit.service import record_event
from app.modules.catalogue.commands import authorize, claim
from app.modules.catalogue.router import (
    READ_ERRORS,
    WRITE_ERRORS,
    Actor,
    Db,
    RequestId,
    WorkflowRoute,
)
from app.modules.catalogue.versions import store_date
from app.modules.identity.authorization import PermissionCode
from app.modules.inventory import operations
from app.modules.inventory.expiry import ExpiryState, assess_expiry
from app.modules.inventory.integrity_models import (
    BlockedCustody,
    CountLine,
    CountSession,
    DamageObservation,
    InventoryException,
    InventoryRequest,
    LotBinBalance,
    ReconciliationRun,
)
from app.modules.inventory.models import Lot, StoreInventory
from app.modules.inventory.reconciliation import reconcile
from app.modules.platform.stores import active_store_timezone

router = APIRouter(
    route_class=WorkflowRoute,
    tags=["inventory integrity"],
    responses=WRITE_ERRORS,
)
PREFIX = "/staff/stores/{store_id}/inventory"
MANAGER = "/manager/stores/{store_id}/inventory"
CAPTURE = PermissionCode.COUNT_CAPTURE
REVIEW = PermissionCode.QUARANTINE_DECIDE
READ = PermissionCode.RECEIPT_REVIEW
Limit = Annotated[int, Query(ge=1, le=200)]


class Record(BaseModel):
    model_config = ConfigDict(from_attributes=True)


class Page[T](BaseModel):
    items: list[T]
    next_after: UUID | None = None


class Balances(Record):
    physical_on_hand: int
    sellable_on_hand: int
    reserved: int
    picked_for_orders: int
    blocked_on_hand: int

    @computed_field
    @property
    def available(self) -> int:
        return self.sellable_on_hand - self.reserved


class Summary(Balances):
    store_id: UUID
    sku_id: UUID
    version: int


class LotView(Balances):
    id: UUID
    store_id: UUID
    sku_id: UUID
    product_version_id: UUID
    label_version_id: UUID
    bin_id: UUID
    batch_no: str
    expires_on: date | None
    status: str
    safety_hold: bool
    blocked_cause: str


class HoldView(Record):
    cause: operations.Cause
    quantity: int


class BinView(Balances):
    lot_id: UUID
    bin_id: UUID
    holds: list[HoldView] = []


class LotDetail(LotView):
    revision: int
    bins: list[BinView]


class ExpiryView(LotView):
    expiry_state: ExpiryState


class CountLineView(Record):
    id: UUID
    sku_id: UUID
    lot_id: UUID
    bin_id: UUID
    revision: int
    expected: int
    observed: int | None
    discrepancy: int | None
    evidence_id: UUID | None
    remarks: str | None
    observed_at: datetime | None


class CountView(Record):
    id: UUID
    store_id: UUID
    counter_id: UUID
    recount_of_id: UUID | None
    review_status: Literal["PENDING", "STALE", "REVIEWED", "RECOUNT_REQUIRED"] | None
    reviewer_id: UUID | None
    review_reason: str | None
    created_at: datetime
    submitted_at: datetime | None
    reviewed_at: datetime | None


class CountDetail(CountView):
    lines: list[CountLineView]


class RequestView(Record):
    id: UUID
    store_id: UUID
    lot_id: UUID
    bin_id: UUID
    count_line_id: UUID | None
    maker_id: UUID
    reviewer_id: UUID | None
    evidence_id: UUID
    kind: Literal["ADJUSTMENT", "DISPOSAL"]
    state: Literal["PENDING", "APPROVED", "REJECTED"]
    cause: operations.DisposalCause | None
    quantity: int
    revision: int
    reason: str
    decision_reason: str | None
    created_at: datetime
    decided_at: datetime | None


class DamageView(Record):
    id: UUID
    store_id: UUID
    lot_id: UUID
    bin_id: UUID
    evidence_id: UUID
    actor_id: UUID
    cause: str
    quantity: int
    revision: int
    reason: str
    deferred: bool
    request_id: UUID
    created_at: datetime


class TransferView(BaseModel):
    movement_id: UUID


class ExceptionView(Record):
    id: UUID
    store_id: UUID
    lot_id: UUID | None
    sku_id: UUID | None
    code: str
    details: dict[str, object]
    request_id: UUID
    opened_at: datetime
    last_seen_at: datetime
    acknowledged_at: datetime | None
    acknowledged_by: UUID | None
    acknowledgement: str | None
    resolved_at: datetime | None


class RunView(Record):
    id: UUID
    store_id: UUID
    request_id: UUID
    actor_id: UUID | None
    issue_count: int
    created_at: datetime


class Finding(BaseModel):
    code: str
    lot_id: UUID | None
    sku_id: UUID | None
    details: dict[str, object]


class RunDetail(RunView):
    findings: list[Finding]


class Acknowledgement(operations.Body):
    reason: operations.Reason


async def _write[T: BaseModel](
    db: AsyncSession,
    actor: Actor,
    key: UUID,
    store_id: UUID,
    permission: PermissionCode,
    name: str,
    body: BaseModel | None,
    result: type[T],
    execute: Callable[[], Awaitable[T]],
) -> T:
    await authorize(db, actor, store_id, permission)
    command = await claim(
        db,
        actor.user_id,
        key,
        f"inventory:{store_id}:{name}",
        body.model_dump(mode="json") if body else {},
    )
    if command.result is not None:
        return result.model_validate(command.result)
    output = await execute()
    command.result = output.model_dump(mode="json")
    await db.commit()
    return output


async def _rows(db: Db, stmt, key, after: UUID | None, limit: int):
    if after:
        stmt = stmt.where(key > after)
    return list(await db.scalars(stmt.order_by(key).limit(limit + 1)))


def _page[T: BaseModel](rows: list, view: type[T], limit: int, *, key: str = "id") -> Page[T]:
    return Page(
        items=[view.model_validate(row) for row in rows[:limit]],
        next_after=getattr(rows[limit - 1], key) if len(rows) > limit else None,
    )


@router.get(PREFIX + "/summaries", responses=READ_ERRORS)
async def summaries(
    store_id: UUID, db: Db, actor: Actor, after: UUID | None = None, limit: Limit = 50
) -> Page[Summary]:
    await authorize(db, actor, store_id, READ)
    rows = await _rows(
        db,
        select(StoreInventory).where(StoreInventory.store_id == store_id),
        StoreInventory.sku_id,
        after,
        limit,
    )
    return _page(rows, Summary, limit, key="sku_id")


@router.get(PREFIX + "/lots", responses=READ_ERRORS)
async def lots(
    store_id: UUID,
    db: Db,
    actor: Actor,
    sku_id: UUID | None = None,
    bin_id: UUID | None = None,
    after: UUID | None = None,
    limit: Limit = 50,
) -> Page[LotView]:
    await authorize(db, actor, store_id, READ)
    stmt = select(Lot).where(Lot.store_id == store_id)
    if sku_id:
        stmt = stmt.where(Lot.sku_id == sku_id)
    if bin_id:
        stmt = stmt.where(
            select(LotBinBalance.lot_id)
            .where(
                LotBinBalance.store_id == store_id,
                LotBinBalance.bin_id == bin_id,
                LotBinBalance.lot_id == Lot.id,
                LotBinBalance.physical_on_hand > 0,
            )
            .exists()
        )
    return _page(await _rows(db, stmt, Lot.id, after, limit), LotView, limit)


@router.get(PREFIX + "/lots/{lot_id}", responses=READ_ERRORS)
async def lot_detail(store_id: UUID, lot_id: UUID, db: Db, actor: Actor) -> LotDetail:
    await authorize(db, actor, store_id, READ)
    # One SQL statement provides a coherent snapshot of the counters and cause quantities.
    rows = (
        await db.execute(
            select(Lot, StoreInventory.version, LotBinBalance, BlockedCustody)
            .join(
                StoreInventory,
                (StoreInventory.store_id == Lot.store_id) & (StoreInventory.sku_id == Lot.sku_id),
            )
            .outerjoin(LotBinBalance, LotBinBalance.lot_id == Lot.id)
            .outerjoin(
                BlockedCustody,
                (BlockedCustody.lot_id == LotBinBalance.lot_id)
                & (BlockedCustody.bin_id == LotBinBalance.bin_id),
            )
            .where(Lot.id == lot_id, Lot.store_id == store_id)
            .order_by(LotBinBalance.bin_id, BlockedCustody.cause)
        )
    ).all()
    if not rows:
        raise CommandProblem(404, "LOT_NOT_FOUND")
    bins = {}
    for _, _, bin_row, hold in rows:
        if bin_row:
            view = bins.setdefault(bin_row.bin_id, BinView.model_validate(bin_row))
            if hold:
                view.holds.append(HoldView.model_validate(hold))
    lot, revision, _, _ = rows[0]
    return LotDetail(
        **LotView.model_validate(lot).model_dump(exclude={"available"}),
        revision=revision,
        bins=list(bins.values()),
    )


@router.get(PREFIX + "/expiry", responses=READ_ERRORS)
async def expiry(
    store_id: UUID,
    db: Db,
    actor: Actor,
    state: ExpiryState | None = None,
    after: UUID | None = None,
    limit: Limit = 50,
) -> Page[ExpiryView]:
    await authorize(db, actor, store_id, READ)
    timezone = await _timezone(db, store_id)
    now = datetime.now(UTC)
    today = store_date(now, timezone)
    stmt = select(Lot).where(Lot.store_id == store_id, Lot.physical_on_hand > 0)
    if state == "EXPIRY":
        stmt = stmt.where(Lot.expires_on <= today)
    elif state == "MISSING_EXPIRY":
        stmt = stmt.where(Lot.expires_on.is_(None))
    elif state == "NEAR_EXPIRY":
        stmt = stmt.where(
            Lot.expires_on.between(
                today + timedelta(days=1),
                today + timedelta(days=settings.inventory_near_expiry_days),
            )
        )
    candidates = await _rows(db, stmt, Lot.id, after, limit)
    items = []
    for lot in candidates[:limit]:
        assessed = await assess_expiry(
            db, lot, now, timezone, near_days=settings.inventory_near_expiry_days
        )
        if (state is None and assessed != "CURRENT") or assessed == state:
            items.append(
                ExpiryView(
                    **LotView.model_validate(lot).model_dump(exclude={"available"}),
                    expiry_state=assessed,
                )
            )
    return Page(
        items=items, next_after=candidates[limit - 1].id if len(candidates) > limit else None
    )


async def _timezone(db: AsyncSession, store_id: UUID) -> str:
    timezone = await active_store_timezone(db, store_id)
    if timezone is None:
        raise CommandProblem(404, "STORE_NOT_FOUND")
    return timezone


async def _count_detail(db: Db, session: CountSession) -> CountDetail:
    lines = (
        await db.execute(
            select(*CountLine.__table__.c, Lot.sku_id)
            .join(Lot, Lot.id == CountLine.lot_id)
            .where(CountLine.session_id == session.id)
            .order_by(CountLine.lot_id, CountLine.bin_id)
        )
    ).mappings()
    return CountDetail(
        **CountView.model_validate(session).model_dump(),
        lines=[CountLineView.model_validate(line) for line in lines],
    )


@router.post(PREFIX + "/counts")
async def create_count(
    store_id: UUID, body: operations.CountCreate, key: RequestId, db: Db, actor: Actor
) -> CountDetail:
    async def execute() -> CountDetail:
        session = await operations.create_count(db, store_id, actor.user_id, key, body)
        return await _count_detail(db, session)

    return await _write(
        db, actor, key, store_id, CAPTURE, "count:create", body, CountDetail, execute
    )


@router.get(PREFIX + "/counts/{session_id}", responses=READ_ERRORS)
async def read_count(store_id: UUID, session_id: UUID, db: Db, actor: Actor) -> CountDetail:
    await authorize(db, actor, store_id, READ)
    session = await operations.count_session(db, store_id, session_id)
    return await _count_detail(db, session)


@router.get(MANAGER + "/counts", responses=READ_ERRORS)
async def list_counts(
    store_id: UUID, db: Db, actor: Actor, after: UUID | None = None, limit: Limit = 50
) -> Page[CountView]:
    await authorize(db, actor, store_id, REVIEW)
    return _page(
        await _rows(
            db,
            select(CountSession).where(CountSession.store_id == store_id),
            CountSession.id,
            after,
            limit,
        ),
        CountView,
        limit,
    )


@router.post(PREFIX + "/counts/{session_id}/submit")
async def submit_count(
    store_id: UUID,
    session_id: UUID,
    body: operations.CountSubmit,
    key: RequestId,
    db: Db,
    actor: Actor,
) -> CountDetail:
    async def execute() -> CountDetail:
        session = await operations.count_session(db, store_id, session_id, lock=True)
        await operations.submit_count(db, session, actor.user_id, key, body)
        return await _count_detail(db, session)

    return await _write(
        db, actor, key, store_id, CAPTURE, f"count:{session_id}:submit", body, CountDetail, execute
    )


@router.post(MANAGER + "/counts/{session_id}/review")
async def review_count(
    store_id: UUID, session_id: UUID, body: operations.Review, key: RequestId, db: Db, actor: Actor
) -> CountDetail:
    async def execute() -> CountDetail:
        session = await operations.count_session(db, store_id, session_id, lock=True)
        await operations.review_count(db, session, actor.user_id, key, body)
        return await _count_detail(db, session)

    return await _write(
        db, actor, key, store_id, REVIEW, f"count:{session_id}:review", body, CountDetail, execute
    )


@router.post(PREFIX + "/adjustments")
async def create_adjustment(
    store_id: UUID, body: operations.AdjustmentCreate, key: RequestId, db: Db, actor: Actor
) -> RequestView:
    async def execute() -> RequestView:
        return RequestView.model_validate(
            await operations.request_adjustment(db, store_id, actor.user_id, key, body)
        )

    return await _write(
        db, actor, key, store_id, CAPTURE, "adjustment:create", body, RequestView, execute
    )


@router.post(PREFIX + "/disposals")
async def create_disposal(
    store_id: UUID, body: operations.DisposalCreate, key: RequestId, db: Db, actor: Actor
) -> RequestView:
    async def execute() -> RequestView:
        return RequestView.model_validate(
            await operations.request_disposal(db, store_id, actor.user_id, key, body)
        )

    return await _write(
        db,
        actor,
        key,
        store_id,
        PermissionCode.QUARANTINE_FLAG,
        "disposal:create",
        body,
        RequestView,
        execute,
    )


@router.get(MANAGER + "/requests", responses=READ_ERRORS)
async def list_requests(
    store_id: UUID,
    db: Db,
    actor: Actor,
    pending_only: bool = True,
    after: UUID | None = None,
    limit: Limit = 50,
) -> Page[RequestView]:
    await authorize(db, actor, store_id, REVIEW)
    stmt = select(InventoryRequest).where(InventoryRequest.store_id == store_id)
    if pending_only:
        stmt = stmt.where(InventoryRequest.state == "PENDING")
    return _page(await _rows(db, stmt, InventoryRequest.id, after, limit), RequestView, limit)


@router.post(MANAGER + "/requests/{request_id}/decision")
async def decide_request(
    store_id: UUID,
    request_id: UUID,
    body: operations.Disposition,
    key: RequestId,
    db: Db,
    actor: Actor,
) -> RequestView:
    async def execute() -> RequestView:
        request = await operations.request_record(db, store_id, request_id, lock=True)
        await operations.decide_request(db, request, actor.user_id, key, body)
        return RequestView.model_validate(request)

    return await _write(
        db, actor, key, store_id, REVIEW, f"request:{request_id}:decide", body, RequestView, execute
    )


@router.post(PREFIX + "/damage-reports")
async def damage(
    store_id: UUID, body: operations.DamageCreate, key: RequestId, db: Db, actor: Actor
) -> DamageView:
    async def execute() -> DamageView:
        return DamageView.model_validate(
            await operations.report_damage(db, store_id, actor.user_id, key, body)
        )

    permission = REVIEW if body.cause == "RECALL" else PermissionCode.QUARANTINE_FLAG
    return await _write(
        db, actor, key, store_id, permission, "damage:report", body, DamageView, execute
    )


@router.get(MANAGER + "/damage-reports", responses=READ_ERRORS)
async def list_damage(
    store_id: UUID, db: Db, actor: Actor, after: UUID | None = None, limit: Limit = 50
) -> Page[DamageView]:
    await authorize(db, actor, store_id, REVIEW)
    stmt = select(DamageObservation).where(DamageObservation.store_id == store_id)
    return _page(await _rows(db, stmt, DamageObservation.id, after, limit), DamageView, limit)


@router.post(PREFIX + "/bin-transfers")
async def transfer(
    store_id: UUID, body: operations.Transfer, key: RequestId, db: Db, actor: Actor
) -> TransferView:
    async def execute() -> TransferView:
        return TransferView(
            movement_id=await operations.transfer(db, store_id, actor.user_id, key, body)
        )

    return await _write(
        db,
        actor,
        key,
        store_id,
        PermissionCode.QUARANTINE_FLAG,
        "bin:transfer",
        body,
        TransferView,
        execute,
    )


@router.get(MANAGER + "/exceptions", responses=READ_ERRORS)
async def list_exceptions(
    store_id: UUID,
    db: Db,
    actor: Actor,
    unresolved_only: bool = True,
    after: UUID | None = None,
    limit: Limit = 50,
) -> Page[ExceptionView]:
    await authorize(db, actor, store_id, REVIEW)
    stmt = select(InventoryException).where(InventoryException.store_id == store_id)
    if unresolved_only:
        stmt = stmt.where(InventoryException.resolved_at.is_(None))
    return _page(await _rows(db, stmt, InventoryException.id, after, limit), ExceptionView, limit)


@router.post(MANAGER + "/exceptions/{exception_id}/acknowledge")
async def acknowledge(
    store_id: UUID, exception_id: UUID, body: Acknowledgement, key: RequestId, db: Db, actor: Actor
) -> ExceptionView:
    async def execute() -> ExceptionView:
        exception = await db.scalar(
            select(InventoryException)
            .where(InventoryException.id == exception_id, InventoryException.store_id == store_id)
            .with_for_update()
        )
        if exception is None:
            raise CommandProblem(404, "INVENTORY_EXCEPTION_NOT_FOUND")
        if exception.resolved_at or exception.acknowledged_at:
            raise CommandProblem(409, "INVENTORY_EXCEPTION_ALREADY_REVIEWED")
        exception.acknowledged_at = datetime.now(UTC)
        exception.acknowledged_by = actor.user_id
        exception.acknowledgement = body.reason
        record_event(
            db,
            action="inventory.exception.acknowledge",
            outcome="SUCCESS",
            target_type="inventory_exception",
            target_id=exception.id,
            store_id=store_id,
            actor_user_id=actor.user_id,
            request_id=key,
            facts={"reason": body.reason},
        )
        return ExceptionView.model_validate(exception)

    return await _write(
        db,
        actor,
        key,
        store_id,
        REVIEW,
        f"exception:{exception_id}:acknowledge",
        body,
        ExceptionView,
        execute,
    )


@router.get(MANAGER + "/reconciliation", responses=READ_ERRORS)
async def reconciliation_runs(
    store_id: UUID, db: Db, actor: Actor, after: UUID | None = None, limit: Limit = 50
) -> Page[RunView]:
    await authorize(db, actor, store_id, REVIEW)
    stmt = select(ReconciliationRun).where(ReconciliationRun.store_id == store_id)
    return _page(await _rows(db, stmt, ReconciliationRun.id, after, limit), RunView, limit)


@router.post(MANAGER + "/reconciliation")
async def run_reconciliation(store_id: UUID, key: RequestId, db: Db, actor: Actor) -> RunView:
    async def execute() -> RunView:
        run = await reconcile(
            db,
            store_id,
            datetime.now(UTC),
            await _timezone(db, store_id),
            key,
            actor.user_id,
        )
        return RunView.model_validate(run)

    return await _write(
        db, actor, key, store_id, REVIEW, "reconciliation:run", None, RunView, execute
    )


@router.get(MANAGER + "/reconciliation/{run_id}", responses=READ_ERRORS)
async def reconciliation_detail(store_id: UUID, run_id: UUID, db: Db, actor: Actor) -> RunDetail:
    await authorize(db, actor, store_id, REVIEW)
    row = await db.scalar(
        select(ReconciliationRun).where(
            ReconciliationRun.store_id == store_id, ReconciliationRun.id == run_id
        )
    )
    if row is None:
        raise CommandProblem(404, "RECONCILIATION_RUN_NOT_FOUND")
    return RunDetail.model_validate(row)
