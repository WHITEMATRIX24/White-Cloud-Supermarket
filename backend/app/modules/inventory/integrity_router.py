from collections.abc import Awaitable, Callable
from datetime import UTC, date, datetime, timedelta
from typing import Annotated, Literal
from uuid import UUID

from fastapi import APIRouter, Query
from pydantic import BaseModel, ConfigDict, computed_field
from sqlalchemy import case, func, or_, select
from sqlalchemy.ext.asyncio import AsyncSession
from sqlalchemy.orm import defer

from app.core.config import settings
from app.core.problems import CommandProblem
from app.modules.audit.service import record_event
from app.modules.catalogue.commands import authorize, claim
from app.modules.catalogue.media_models import ProductMedia
from app.modules.catalogue.models import ProductVersion, Sku, SkuBarcode
from app.modules.catalogue.router import (
    READ_ERRORS,
    WRITE_ERRORS,
    Actor,
    Db,
    RequestId,
    WorkflowRoute,
)
from app.modules.catalogue.versions import inventory_product_names, store_date
from app.modules.identity.authorization import PermissionCode
from app.modules.inventory import assembly, operations
from app.modules.inventory import recovery as pack_recovery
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
from app.modules.inventory.models import AssemblyBatch, AssemblyInput, Bin, Lot, StoreInventory
from app.modules.inventory.reconciliation import reconcile
from app.modules.platform.stores import active_store_timezone

router = APIRouter(
    route_class=WorkflowRoute,
    tags=["inventory integrity"],
    responses=WRITE_ERRORS,
)
PREFIX = "/staff/stores/{store_id}/inventory"

# Match ProductVersion.catalogue_name in inventory projections, filters and ordering.
_DISPLAY_NAME = case(
    (
        (ProductVersion.brand == "White Cloud Demo") & ProductVersion.name.startswith("Demo "),
        func.substr(ProductVersion.name, 6),
    ),
    else_=ProductVersion.name,
)
MANAGER = "/manager/stores/{store_id}/inventory"
CAPTURE = PermissionCode.COUNT_CAPTURE
REVIEW = PermissionCode.QUARANTINE_DECIDE
READ = PermissionCode.RECEIPT_REVIEW
Limit = Annotated[int, Query(ge=1, le=200)]


@router.post(MANAGER + "/assemblies")
async def assemble_stock(
    store_id: UUID, body: assembly.Assemble, key: RequestId, actor: Actor, db: Db
) -> assembly.AssemblyView:
    await authorize(db, actor, store_id, REVIEW)
    command = await claim(
        db, actor.user_id, key, f"assemble:{store_id}", body.model_dump(mode="json")
    )
    if command.result is not None:
        return assembly.AssemblyView.model_validate(command.result)
    result = await assembly.assemble(db, store_id, actor.user_id, key, body)
    command.result = result.model_dump(mode="json")
    await db.commit()
    return result


@router.post(MANAGER + "/assemblies/{assembly_id}/reverse")
async def reverse_assembly(
    store_id: UUID,
    assembly_id: UUID,
    body: assembly.ReverseAssembly,
    key: RequestId,
    actor: Actor,
    db: Db,
) -> assembly.AssemblyView:
    await authorize(db, actor, store_id, REVIEW)
    command = await claim(
        db,
        actor.user_id,
        key,
        f"reverse-assembly:{store_id}:{assembly_id}",
        body.model_dump(mode="json"),
    )
    if command.result is not None:
        return assembly.AssemblyView.model_validate(command.result)
    result = await assembly.reverse(db, store_id, actor.user_id, key, assembly_id, body)
    command.result = result.model_dump(mode="json")
    await db.commit()
    return result


class Record(BaseModel):
    model_config = ConfigDict(from_attributes=True)


class Page[T](BaseModel):
    items: list[T]
    next_after: UUID | None = None


class AssemblyListRow(BaseModel):
    product_version_id: UUID
    id: UUID
    lot_id: UUID
    product_name: str
    quantity: int
    state: str
    batch_no: str
    created_at: datetime
    source_lots: list[dict] = []


@router.get(MANAGER + "/assemblies")
async def list_assemblies(
    store_id: UUID, actor: Actor, db: Db, after: UUID | None = None, limit: Limit = 25
) -> Page[AssemblyListRow]:
    await authorize(db, actor, store_id, READ)
    stmt = (
        select(AssemblyBatch, Lot, _DISPLAY_NAME)
        .join(Lot, Lot.assembly_id == AssemblyBatch.id)
        .join(ProductVersion, ProductVersion.id == Lot.product_version_id)
        .where(AssemblyBatch.store_id == store_id)
    )
    if after:
        stmt = stmt.where(AssemblyBatch.id > after)
    records = (await db.execute(stmt.order_by(AssemblyBatch.id).limit(limit + 1))).all()
    result = []
    for batch, lot, name in records[:limit]:
        sources = list(
            await db.scalars(select(AssemblyInput).where(AssemblyInput.assembly_id == batch.id))
        )
        result.append(
            AssemblyListRow(
                id=batch.id,
                product_version_id=lot.product_version_id,
                lot_id=lot.id,
                product_name=name,
                quantity=batch.quantity,
                state="REVERSED"
                if batch.reversed_at
                else ("SAFETY_HOLD" if lot.safety_hold else lot.status),
                batch_no=lot.batch_no,
                created_at=batch.created_at,
                source_lots=[
                    {"lot_id": str(i.lot_id), "bin_id": str(i.bin_id), "quantity": i.quantity}
                    for i in sources
                ],
            )
        )
    return Page(items=result, next_after=result[-1].id if len(records) > limit else None)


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
    product_name: str | None = None
    sku_code: str | None = None
    pack_size: str | None = None


class LotView(Balances):
    assembly_id: UUID | None = None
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
    product_name: str | None = None
    pack_size: str | None = None
    original_bin_code: str | None = None
    media_id: UUID | None = None


class HoldView(Record):
    cause: operations.Cause | Literal["RECOVERY"]
    quantity: int


class BinView(Balances):
    lot_id: UUID
    bin_id: UUID
    holds: list[HoldView] = []
    bin_code: str | None = None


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
    product_name: str | None = None
    batch_no: str | None = None
    bin_code: str | None = None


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
    recovery: list[pack_recovery.Line] | None = None
    product_name: str | None = None
    batch_no: str | None = None
    bin_code: str | None = None
    id: UUID
    store_id: UUID
    lot_id: UUID
    bin_id: UUID
    count_line_id: UUID | None
    damage_observation_id: UUID | None = None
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
    product_name: str | None = None
    batch_no: str | None = None
    bin_code: str | None = None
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


class DamageDisposalView(BaseModel):
    observation: DamageView
    product_name: str
    batch_no: str
    bin_code: str
    expected_revision: int
    blocked_quantity: int
    request: RequestView | None
    blocker: str | None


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
    product_name: str | None = None
    batch_no: str | None = None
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
    payload = body.model_dump(mode="json") if body else {}
    if isinstance(body, operations.DisposalCreate) and body.recover_lot_ids is None:
        payload.pop("recover_lot_ids", None)  # Preserve existing disposal retry signatures.
    command = await claim(
        db,
        actor.user_id,
        key,
        f"inventory:{store_id}:{name}",
        payload,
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


async def _inventory_display_metadata(db: Db, store_id: UUID, items: list) -> None:
    """Read existing lot identity and bin names in bounded, store-scoped queries."""
    lot_ids = {getattr(item, "lot_id", item.id) for item in items}
    bin_ids = {item.bin_id for item in items}
    if not items:
        return
    lots = {
        lot_id: (name, batch)
        for lot_id, name, batch in (
            await db.execute(
                select(Lot.id, _DISPLAY_NAME, Lot.batch_no)
                .join(ProductVersion, ProductVersion.id == Lot.product_version_id)
                .where(Lot.store_id == store_id, Lot.id.in_(lot_ids))
            )
        ).all()
    }
    bins = dict(
        (
            await db.execute(
                select(Bin.id, Bin.code).where(Bin.store_id == store_id, Bin.id.in_(bin_ids))
            )
        ).all()
    )
    for item in items:
        meta = lots.get(getattr(item, "lot_id", item.id))
        if meta:
            item.product_name = meta[0]
            if not isinstance(item, LotView):
                item.batch_no = meta[1]
        if isinstance(item, LotView):
            item.original_bin_code = bins.get(item.bin_id)
        else:
            item.bin_code = bins.get(item.bin_id)


@router.get(PREFIX + "/summaries", responses=READ_ERRORS)
async def summaries(
    store_id: UUID,
    db: Db,
    actor: Actor,
    after: UUID | None = None,
    limit: Limit = 50,
    q: Annotated[str, Query(max_length=100)] = "",
    sort_by: Literal["product_name", "physical_on_hand", "available", "blocked_on_hand", "sku_code"]
    | None = None,
    direction: Literal["asc", "desc"] = "asc",
    offset: Annotated[int, Query(ge=0, le=1000000)] = 0,
    stock_state: Literal["AVAILABLE", "OUT_OF_STOCK", "BLOCKED"] | None = None,
    min_available: Annotated[int | None, Query(ge=0)] = None,
    max_available: Annotated[int | None, Query(ge=0)] = None,
) -> Page[Summary]:
    await authorize(db, actor, store_id, READ)
    latest_version = (
        select(ProductVersion.id)
        .where(ProductVersion.sku_id == StoreInventory.sku_id)
        .order_by(ProductVersion.version.desc(), ProductVersion.id)
        .limit(1)
        .correlate(StoreInventory)
        .scalar_subquery()
    )
    stmt = (
        select(
            StoreInventory,
            Sku.sku_code,
            _DISPLAY_NAME,
            ProductVersion.net_quantity,
            ProductVersion.quantity_unit,
        )
        .join(Sku, Sku.id == StoreInventory.sku_id)
        .outerjoin(ProductVersion, ProductVersion.id == latest_version)
        .where(
            StoreInventory.store_id == store_id,
            or_(StoreInventory.physical_on_hand > 0, Sku.is_active),
        )
    )
    if q.strip():
        search = q.strip()
        stmt = stmt.where(
            or_(
                _DISPLAY_NAME.icontains(search, autoescape=True),
                ProductVersion.brand.icontains(search, autoescape=True),
                select(SkuBarcode.id)
                .where(
                    SkuBarcode.sku_id == StoreInventory.sku_id,
                    SkuBarcode.retired_at.is_(None),
                    SkuBarcode.normalized_code.icontains(search, autoescape=True),
                )
                .exists(),
                Sku.sku_code.icontains(search, autoescape=True),
            )
        )
    available = StoreInventory.sellable_on_hand - StoreInventory.reserved
    if stock_state == "AVAILABLE":
        stmt = stmt.where(available > 0)
    elif stock_state == "OUT_OF_STOCK":
        stmt = stmt.where(available == 0)
    elif stock_state == "BLOCKED":
        stmt = stmt.where(StoreInventory.blocked_on_hand > 0)
    if min_available is not None:
        stmt = stmt.where(available >= min_available)
    if max_available is not None:
        stmt = stmt.where(available <= max_available)
    if min_available is not None and max_available is not None and min_available > max_available:
        raise CommandProblem(422, "INVALID_QUANTITY_RANGE")
    if sort_by or offset:
        if after:
            raise CommandProblem(422, "PAGINATION_MODE_CONFLICT")
        col = {
            "product_name": _DISPLAY_NAME,
            "physical_on_hand": StoreInventory.physical_on_hand,
            "available": available,
            "blocked_on_hand": StoreInventory.blocked_on_hand,
            "sku_code": Sku.sku_code,
        }[sort_by or "product_name"]
        stmt = stmt.order_by(
            (col.asc() if direction == "asc" else col.desc()).nulls_last(), StoreInventory.sku_id
        ).offset(offset)
    else:
        if after:
            stmt = stmt.where(StoreInventory.sku_id > after)
        stmt = stmt.order_by(StoreInventory.sku_id)
    rows = (await db.execute(stmt.limit(limit + 1))).all()
    return Page(
        items=[
            Summary(
                **Summary.model_validate(stock).model_dump(
                    exclude={"available", "product_name", "sku_code", "pack_size"}
                ),
                product_name=name,
                sku_code=code,
                pack_size=f"{quantity.normalize():f} {unit}"
                if quantity is not None and unit
                else None,
            )
            for stock, code, name, quantity, unit in rows[:limit]
        ],
        next_after=rows[limit - 1][0].sku_id if len(rows) > limit else None,
    )


@router.get(PREFIX + "/lots", responses=READ_ERRORS)
async def lots(
    store_id: UUID,
    db: Db,
    actor: Actor,
    sku_id: UUID | None = None,
    bin_id: UUID | None = None,
    after: UUID | None = None,
    limit: Limit = 50,
    q: Annotated[str, Query(max_length=100)] = "",
    sort_by: Literal[
        "product_name", "physical_on_hand", "available", "blocked_on_hand", "batch_no", "expires_on"
    ]
    | None = None,
    direction: Literal["asc", "desc"] = "asc",
    offset: Annotated[int, Query(ge=0, le=1000000)] = 0,
    stock_state: Literal["AVAILABLE", "OUT_OF_STOCK", "BLOCKED"] | None = None,
    min_available: Annotated[int | None, Query(ge=0)] = None,
    max_available: Annotated[int | None, Query(ge=0)] = None,
    expires_before: date | None = None,
    shelf: Annotated[str | None, Query(max_length=100)] = None,
    group_by_sku: bool = False,
) -> Page[LotView]:
    await authorize(db, actor, store_id, READ)
    media_id = (
        select(ProductMedia.id)
        .where(
            ProductMedia.store_id == store_id,
            ProductMedia.version_id == Lot.product_version_id,
            ProductMedia.state == "PUBLISHED",
        )
        .order_by(ProductMedia.display_order, ProductMedia.id)
        .limit(1)
        .correlate(Lot)
        .scalar_subquery()
    )
    stmt = (
        select(
            Lot,
            _DISPLAY_NAME,
            ProductVersion.net_quantity,
            ProductVersion.quantity_unit,
            Bin.code,
            media_id,
        )
        .join(ProductVersion, ProductVersion.id == Lot.product_version_id)
        .join(Bin, (Bin.id == Lot.bin_id) & (Bin.store_id == store_id))
        .where(
            Lot.store_id == store_id,
            or_(
                Lot.physical_on_hand > 0,
                select(Sku.id).where(Sku.id == Lot.sku_id, Sku.is_active).exists(),
            ),
        )
    )
    if q.strip():
        search = q.strip()
        stmt = stmt.where(
            or_(
                _DISPLAY_NAME.icontains(search, autoescape=True),
                ProductVersion.brand.icontains(search, autoescape=True),
                select(SkuBarcode.id)
                .where(
                    SkuBarcode.sku_id == Lot.sku_id,
                    SkuBarcode.retired_at.is_(None),
                    SkuBarcode.normalized_code.icontains(search, autoescape=True),
                )
                .exists(),
                Lot.batch_no.icontains(search, autoescape=True),
                select(LotBinBalance.lot_id)
                .join(Bin, (Bin.id == LotBinBalance.bin_id) & (Bin.store_id == store_id))
                .where(
                    LotBinBalance.lot_id == Lot.id,
                    LotBinBalance.store_id == store_id,
                    Bin.code.icontains(search, autoescape=True),
                )
                .correlate(Lot)
                .exists(),
            )
        )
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
    available = Lot.sellable_on_hand - Lot.reserved
    if stock_state == "AVAILABLE":
        stmt = stmt.where(available > 0)
    elif stock_state == "OUT_OF_STOCK":
        stmt = stmt.where(available == 0)
    elif stock_state == "BLOCKED":
        stmt = stmt.where(Lot.blocked_on_hand > 0)
    if min_available is not None:
        stmt = stmt.where(available >= min_available)
    if max_available is not None:
        stmt = stmt.where(available <= max_available)
    if min_available is not None and max_available is not None and min_available > max_available:
        raise CommandProblem(422, "INVALID_QUANTITY_RANGE")
    if expires_before:
        stmt = stmt.where(Lot.expires_on <= expires_before)
    if shelf:
        stmt = stmt.where(
            select(LotBinBalance.lot_id)
            .join(Bin, (Bin.id == LotBinBalance.bin_id) & (Bin.store_id == store_id))
            .where(
                LotBinBalance.store_id == store_id,
                LotBinBalance.lot_id == Lot.id,
                LotBinBalance.physical_on_hand > 0,
                Bin.code.icontains(shelf, autoescape=True),
            )
            .correlate(Lot)
            .exists()
        )
    if group_by_sku:
        if after:
            raise CommandProblem(422, "PAGINATION_MODE_CONFLICT")
        # Page matching products before expanding their lots, in one database snapshot.
        order_key = {
            "product_name": func.min(_DISPLAY_NAME),
            "physical_on_hand": func.sum(Lot.physical_on_hand),
            "available": func.sum(available),
            "blocked_on_hand": func.sum(Lot.blocked_on_hand),
            "batch_no": func.min(Lot.batch_no),
            "expires_on": func.min(Lot.expires_on),
        }[sort_by or "product_name"]

        def ordered(col):
            return (col.asc() if direction == "asc" else col.desc()).nulls_last()

        products = (
            stmt.with_only_columns(Lot.sku_id, order_key.label("sort_value"))
            .group_by(Lot.sku_id)
            .order_by(ordered(order_key), Lot.sku_id)
            .offset(offset)
            .limit(limit + 1)
            .subquery()
        )
        stmt = stmt.join(products, products.c.sku_id == Lot.sku_id).order_by(
            ordered(products.c.sort_value), Lot.sku_id, Lot.expires_on.asc().nulls_last(), Lot.id
        )
        rows = (await db.execute(stmt)).all()
        keys = list(dict.fromkeys(row[0].sku_id for row in rows))
        next_id = keys[limit - 1] if len(keys) > limit else None
        if next_id:
            rows = [row for row in rows if row[0].sku_id != keys[-1]]
    else:
        if sort_by or offset:
            if after:
                raise CommandProblem(422, "PAGINATION_MODE_CONFLICT")
            col = {
                "product_name": _DISPLAY_NAME,
                "physical_on_hand": Lot.physical_on_hand,
                "available": available,
                "blocked_on_hand": Lot.blocked_on_hand,
                "batch_no": Lot.batch_no,
                "expires_on": Lot.expires_on,
            }[sort_by or "product_name"]
            stmt = stmt.order_by(
                (col.asc() if direction == "asc" else col.desc()).nulls_last(), Lot.id
            ).offset(offset)
        else:
            if after:
                stmt = stmt.where(Lot.id > after)
            stmt = stmt.order_by(Lot.id)
        rows = (await db.execute(stmt.limit(limit + 1))).all()
        next_id = rows[limit - 1][0].id if len(rows) > limit else None
        rows = rows[:limit]
    return Page(
        items=[
            LotView(
                **LotView.model_validate(lot).model_dump(
                    exclude={
                        "available",
                        "product_name",
                        "pack_size",
                        "original_bin_code",
                        "media_id",
                    }
                ),
                product_name=name,
                pack_size=f"{quantity.normalize():f} {unit}"
                if quantity is not None and unit
                else None,
                original_bin_code=code,
                media_id=image,
            )
            for lot, name, quantity, unit, code, image in rows
        ],
        next_after=next_id,
    )


@router.get(PREFIX + "/lots/{lot_id}", responses=READ_ERRORS)
async def lot_detail(store_id: UUID, lot_id: UUID, db: Db, actor: Actor) -> LotDetail:
    await authorize(db, actor, store_id, READ)
    # One SQL statement provides a coherent snapshot of the counters and cause quantities.
    rows = (
        await db.execute(
            select(Lot, StoreInventory.version, LotBinBalance, BlockedCustody, Bin.code)
            .join(
                StoreInventory,
                (StoreInventory.store_id == Lot.store_id) & (StoreInventory.sku_id == Lot.sku_id),
            )
            .outerjoin(LotBinBalance, LotBinBalance.lot_id == Lot.id)
            .outerjoin(Bin, (Bin.id == LotBinBalance.bin_id) & (Bin.store_id == store_id))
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
    for _, _, bin_row, hold, code in rows:
        if bin_row:
            view = bins.setdefault(bin_row.bin_id, BinView.model_validate(bin_row))
            view.bin_code = code
            if hold:
                view.holds.append(HoldView.model_validate(hold))
    lot, revision, _, _, _ = rows[0]
    return LotDetail(
        **LotView.model_validate(lot).model_dump(exclude={"available"}),
        revision=revision,
        bins=list(bins.values()),
    )


class ExpiredStockRow(BaseModel):
    assembly_id: UUID | None = None
    components: list[pack_recovery.Component] = []
    lot_id: UUID
    bin_id: UUID
    bin_code: str
    product_name: str
    batch_no: str
    expires_on: date
    quantity: int
    revision: int


class ExpiredStockPage(BaseModel):
    total: int
    items: list[ExpiredStockRow]


@router.get(PREFIX + "/expired-stock", responses=READ_ERRORS)
async def expired_stock(
    store_id: UUID,
    db: Db,
    actor: Actor,
    offset: Annotated[int, Query(ge=0)] = 0,
    limit: Limit = 50,
) -> ExpiredStockPage:
    await authorize(db, actor, store_id, PermissionCode.QUARANTINE_FLAG)
    today = store_date(datetime.now(UTC), await _timezone(db, store_id))
    pending = operations.pending_expiry_request(
        store_id, BlockedCustody.lot_id, BlockedCustody.bin_id
    )
    stmt = (
        select(
            BlockedCustody.lot_id,
            Lot.assembly_id,
            BlockedCustody.bin_id,
            Bin.code.label("bin_code"),
            _DISPLAY_NAME.label("product_name"),
            Lot.batch_no,
            Lot.expires_on,
            BlockedCustody.quantity,
            StoreInventory.version.label("revision"),
        )
        .select_from(BlockedCustody)
        .join(Lot, Lot.id == BlockedCustody.lot_id)
        .join(Bin, Bin.id == BlockedCustody.bin_id)
        .join(ProductVersion, ProductVersion.id == Lot.product_version_id)
        .join(
            StoreInventory,
            (StoreInventory.store_id == Lot.store_id) & (StoreInventory.sku_id == Lot.sku_id),
        )
        .where(
            Lot.store_id == store_id,
            Bin.store_id == store_id,
            BlockedCustody.cause == "EXPIRY",
            Lot.expires_on <= today,
            Lot.safety_hold.is_(False) | pack_recovery.expiry_only_hold(),
            Lot.reserved == 0,
            Lot.picked_for_orders == 0,
            ~pending.exists(),
        )
    )
    total = await db.scalar(select(func.count()).select_from(stmt.subquery()))
    page = stmt.order_by(Lot.expires_on, Lot.id, Bin.id).offset(offset).limit(limit)
    rows = (await db.execute(page)).mappings()
    items = [ExpiredStockRow.model_validate(r) for r in rows]
    parts = await pack_recovery.contents(
        db, store_id, {r.assembly_id for r in items if r.assembly_id}
    )
    for item in items:
        item.components = parts.get(item.assembly_id, [])
    return ExpiredStockPage(total=total, items=items)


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
    await _inventory_display_metadata(db, store_id, items)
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
            select(
                *CountLine.__table__.c,
                Lot.sku_id,
                Lot.batch_no,
                _DISPLAY_NAME.label("product_name"),
                Bin.code.label("bin_code"),
            )
            .join(Lot, Lot.id == CountLine.lot_id)
            .join(ProductVersion, ProductVersion.id == Lot.product_version_id)
            .join(Bin, (Bin.id == CountLine.bin_id) & (Bin.store_id == session.store_id))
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
            select(CountSession).where(
                CountSession.store_id == store_id,
                or_(
                    CountSession.submitted_at.is_not(None),
                    select(CountLine.id)
                    .join(Lot, Lot.id == CountLine.lot_id)
                    .join(Sku, Sku.id == Lot.sku_id)
                    .where(
                        CountLine.session_id == CountSession.id,
                        or_(Sku.is_active, Lot.physical_on_hand > 0),
                    )
                    .exists(),
                ),
            ),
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
    q: Annotated[str, Query(max_length=100)] = "",
    sort_by: Literal["created_at", "quantity", "cause", "product_name", "state", "kind"]
    | None = None,
    direction: Literal["asc", "desc"] = "asc",
    offset: Annotated[int, Query(ge=0, le=1000000)] = 0,
    cause: Annotated[str | None, Query(max_length=32)] = None,
    min_quantity: Annotated[int | None, Query(ge=0)] = None,
    request_state: Literal["PENDING", "APPROVED", "REJECTED"] | None = None,
    recovery_pending: bool = False,
) -> Page[RequestView]:
    await authorize(db, actor, store_id, REVIEW)
    stmt = select(InventoryRequest).where(InventoryRequest.store_id == store_id)
    if recovery_pending:
        stmt = stmt.where(
            InventoryRequest.state == "APPROVED",
            InventoryRequest.recovery.contains([{"state": "BLOCKED"}]),
        )
    elif request_state:
        stmt = stmt.where(InventoryRequest.state == request_state)
    elif pending_only:
        stmt = stmt.where(InventoryRequest.state == "PENDING")
    if q.strip() or sort_by == "product_name":
        stmt = stmt.join(
            Lot, (Lot.id == InventoryRequest.lot_id) & (Lot.store_id == store_id)
        ).join(ProductVersion, ProductVersion.id == Lot.product_version_id)
    if q.strip():
        stmt = stmt.where(
            or_(
                _DISPLAY_NAME.icontains(q.strip(), autoescape=True),
                Lot.batch_no.icontains(q.strip(), autoescape=True),
            )
        )
    if cause:
        stmt = stmt.where(InventoryRequest.cause == cause)
    if min_quantity is not None:
        stmt = stmt.where(InventoryRequest.quantity >= min_quantity)
    if sort_by or offset:
        if after:
            raise CommandProblem(422, "PAGINATION_MODE_CONFLICT")
        col = {
            "created_at": InventoryRequest.created_at,
            "quantity": InventoryRequest.quantity,
            "cause": InventoryRequest.cause,
            "product_name": _DISPLAY_NAME,
            "state": InventoryRequest.state,
            "kind": InventoryRequest.kind,
        }[sort_by or "created_at"]
        found = list(
            await db.scalars(
                stmt.order_by(
                    (col.asc() if direction == "asc" else col.desc()).nulls_last(),
                    InventoryRequest.id,
                )
                .offset(offset)
                .limit(limit + 1)
            )
        )
    else:
        found = await _rows(db, stmt, InventoryRequest.id, after, limit)
    page = _page(found, RequestView, limit)
    await _inventory_display_metadata(db, store_id, page.items)
    return page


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


@router.post(MANAGER + "/requests/{request_id}/recovery/{lot_id}")
async def verify_recovery(
    store_id: UUID,
    request_id: UUID,
    lot_id: UUID,
    body: pack_recovery.Verification,
    key: RequestId,
    db: Db,
    actor: Actor,
) -> RequestView:
    async def execute() -> RequestView:
        request = await operations.request_record(db, store_id, request_id, lock=True)
        await pack_recovery.verify(db, request, lot_id, actor.user_id, key, body)
        return RequestView.model_validate(request)

    return await _write(
        db,
        actor,
        key,
        store_id,
        REVIEW,
        f"recover:{request_id}:{lot_id}",
        body,
        RequestView,
        execute,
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
    store_id: UUID,
    db: Db,
    actor: Actor,
    after: UUID | None = None,
    limit: Limit = 50,
    q: Annotated[str, Query(max_length=100)] = "",
    sort_by: Literal["created_at", "quantity", "cause", "product_name"] | None = None,
    direction: Literal["asc", "desc"] = "asc",
    offset: Annotated[int, Query(ge=0, le=1000000)] = 0,
    cause: Annotated[str | None, Query(max_length=32)] = None,
    min_quantity: Annotated[int | None, Query(ge=0)] = None,
) -> Page[DamageView]:
    await authorize(db, actor, store_id, REVIEW)
    stmt = select(DamageObservation).where(DamageObservation.store_id == store_id)
    if q.strip() or sort_by == "product_name":
        stmt = stmt.join(
            Lot, (Lot.id == DamageObservation.lot_id) & (Lot.store_id == store_id)
        ).join(ProductVersion, ProductVersion.id == Lot.product_version_id)
    if q.strip():
        stmt = stmt.where(
            or_(
                _DISPLAY_NAME.icontains(q.strip(), autoescape=True),
                Lot.batch_no.icontains(q.strip(), autoescape=True),
            )
        )
    if cause:
        stmt = stmt.where(DamageObservation.cause == cause)
    if min_quantity is not None:
        stmt = stmt.where(DamageObservation.quantity >= min_quantity)
    if sort_by or offset:
        if after:
            raise CommandProblem(422, "PAGINATION_MODE_CONFLICT")
        col = {
            "created_at": DamageObservation.created_at,
            "quantity": DamageObservation.quantity,
            "cause": DamageObservation.cause,
            "product_name": _DISPLAY_NAME,
        }[sort_by or "created_at"]
        found = list(
            await db.scalars(
                stmt.order_by(
                    (col.asc() if direction == "asc" else col.desc()).nulls_last(),
                    DamageObservation.id,
                )
                .offset(offset)
                .limit(limit + 1)
            )
        )
    else:
        found = await _rows(db, stmt, DamageObservation.id, after, limit)
    page = _page(found, DamageView, limit)
    await _inventory_display_metadata(db, store_id, page.items)
    return page


@router.get(MANAGER + "/damage-reports/{observation_id}/disposal", responses=READ_ERRORS)
async def damage_disposal_plan(
    store_id: UUID, observation_id: UUID, db: Db, actor: Actor
) -> DamageDisposalView:
    await authorize(db, actor, store_id, REVIEW)
    report = await operations.damage_record(db, store_id, observation_id)
    lot = await db.get(Lot, report.lot_id)
    summary = await db.get(StoreInventory, (store_id, lot.sku_id))
    product = await db.get(ProductVersion, lot.product_version_id)
    location = await db.get(Bin, report.bin_id)
    hold = await db.get(BlockedCustody, (report.lot_id, report.bin_id, "DAMAGE"))
    quantity = hold.quantity if hold else 0
    request = await operations.damage_disposal_status(db, report)
    blocker = None
    if not request or request.state == "REJECTED":
        blocker = (
            "A different authorized employee must review your own damage report."
            if report.actor_id == actor.user_id
            else await operations.damage_disposal_blocker(db, report)
        )
        if not blocker and (lot.safety_hold or lot.reserved or lot.picked_for_orders):
            blocker = "Resolve stock allocations or safety holds first."
        if not blocker and quantity < report.quantity:
            blocker = "Damaged quantity is no longer held in this bin. Reconcile stock first."
    return DamageDisposalView(
        observation=DamageView.model_validate(report),
        product_name=product.catalogue_name,
        batch_no=lot.batch_no,
        bin_code=location.code,
        expected_revision=summary.version,
        blocked_quantity=quantity,
        request=RequestView.model_validate(request) if request else None,
        blocker=blocker,
    )


@router.post(MANAGER + "/damage-reports/{observation_id}/disposal/approve")
async def approve_damage_disposal(
    store_id: UUID,
    observation_id: UUID,
    body: operations.DamageDisposalApproval,
    key: RequestId,
    db: Db,
    actor: Actor,
) -> RequestView:
    async def execute() -> RequestView:
        return RequestView.model_validate(
            await operations.approve_damage_disposal(
                db, store_id, observation_id, actor.user_id, key, body
            )
        )

    return await _write(
        db,
        actor,
        key,
        store_id,
        REVIEW,
        f"damage:{observation_id}:disposal:approve",
        body,
        RequestView,
        execute,
    )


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


# Priority only affects presentation. It never changes eligibility or custody.
_CRITICAL = {
    "SAFETY_HOLD_RECONCILIATION_REQUIRED",
    "NEGATIVE_STOCK",
    "NEGATIVE_STORE_STOCK",
    "INELIGIBLE_SELLABLE_STOCK",
    "STORE_SKU_REFERENCE_MISSING",
    "RESERVATION_ALLOCATION_MISMATCH",
    "PICK_CUSTODY_MISMATCH",
}


class HealthIssue(ExceptionView):
    product_name: str | None = None
    batch_no: str | None = None

    @computed_field
    @property
    def critical(self) -> bool:
        return self.code in _CRITICAL


class HealthPage(BaseModel):
    unaffected_skus: int
    critical: int
    attention: int
    reviewed: int
    latest: RunView | None
    items: list[HealthIssue]
    checks: list[RunView]
    has_more: bool


async def _finding_labels(db: Db, store_id: UUID, items: list[HealthIssue] | list[Finding]):
    ids = {item.lot_id for item in items if item.lot_id}
    lots = {}
    if ids:
        lots = {
            row.id: row
            for row in await db.execute(
                select(Lot.id, Lot.batch_no, Lot.product_version_id).where(
                    Lot.store_id == store_id, Lot.id.in_(ids)
                )
            )
        }
    versions, products = await inventory_product_names(
        db,
        {lot.product_version_id for lot in lots.values()},
        {item.sku_id for item in items if not item.lot_id and item.sku_id},
    )
    for item in items:
        lot = lots.get(item.lot_id)
        if lot:
            item.batch_no = lot.batch_no
            item.product_name = versions.get(lot.product_version_id)
        elif item.sku_id:
            item.product_name = products.get(item.sku_id)


@router.get(MANAGER + "/health", responses=READ_ERRORS)
async def inventory_health(
    store_id: UUID,
    db: Db,
    actor: Actor,
    section: Literal["open", "critical", "attention", "reviewed", "resolved", "checks"] = "open",
    offset: Annotated[int, Query(ge=0)] = 0,
    limit: Limit = 20,
    exception_id: UUID | None = None,
) -> HealthPage:
    await authorize(db, actor, store_id, REVIEW)
    issue = InventoryException
    active = issue.resolved_at.is_(None)
    critical = issue.code.in_(_CRITICAL)
    reviewed = issue.acknowledged_at.is_not(None)
    scope = issue.store_id == store_id
    counts = (
        await db.execute(
            select(
                func.count().filter(critical),
                func.count().filter(~critical),
                func.count().filter(reviewed),
            ).where(scope, active)
        )
    ).one()
    affected = select(issue.id).where(scope, active, issue.sku_id == StoreInventory.sku_id)
    unaffected = await db.scalar(
        select(func.count())
        .select_from(StoreInventory)
        .where(StoreInventory.store_id == store_id, ~affected.exists())
    )
    history = (
        select(ReconciliationRun)
        .options(defer(ReconciliationRun.findings))
        .where(ReconciliationRun.store_id == store_id)
        .order_by(ReconciliationRun.created_at.desc(), ReconciliationRun.id.desc())
    )
    latest = await db.scalar(history.limit(1))
    items = []
    checks = []
    if section == "checks":
        rows = list(await db.scalars(history.offset(offset).limit(limit + 1)))
        checks = [RunView.model_validate(row) for row in rows[:limit]]
    else:
        filters = {
            "open": active,
            "critical": active & critical,
            "attention": active & ~critical,
            "reviewed": active & reviewed,
            "resolved": ~active,
        }
        condition = issue.id == exception_id if exception_id else filters[section]
        stmt = select(issue).where(scope, condition)
        if section == "resolved":
            stmt = stmt.order_by(issue.resolved_at.desc())
        else:
            stmt = stmt.order_by(critical.desc(), reviewed, issue.last_seen_at.desc())
        rows = list(await db.scalars(stmt.order_by(issue.id).offset(offset).limit(limit + 1)))
        items = [HealthIssue.model_validate(row) for row in rows[:limit]]
        await _finding_labels(db, store_id, items)
    return HealthPage(
        unaffected_skus=unaffected,
        critical=counts[0],
        attention=counts[1],
        reviewed=counts[2],
        latest=RunView.model_validate(latest) if latest else None,
        items=items,
        checks=checks,
        has_more=len(rows) > limit,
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
    report = RunDetail.model_validate(row)
    await _finding_labels(db, store_id, report.findings)
    return report
