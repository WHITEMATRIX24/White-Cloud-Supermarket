from collections.abc import Awaitable, Callable
from datetime import UTC, date, datetime
from typing import Annotated, Literal
from uuid import UUID

from fastapi import APIRouter, Query
from pydantic import AwareDatetime, BaseModel, ConfigDict, computed_field

from app.core.effective import ConfigBody, EffectiveConfig
from app.core.idempotency import commit_command
from app.core.problems import CommandProblem
from app.modules.catalogue.router import WRITE_ERRORS, Actor, Db, RequestId, WorkflowRoute
from app.modules.delivery_capacity import service as capacity
from app.modules.delivery_pricing import service as pricing
from app.modules.identity.authorization import PermissionCode, has_permission
from app.modules.platform import operating
from app.modules.platform.delivery_availability import DeliveryEstimate, manager_availability
from app.modules.platform.stores import store_timezone
from app.modules.taxation import delivery as taxation

router = APIRouter(route_class=WorkflowRoute, tags=["delivery operations"], responses=WRITE_ERRORS)
ADMIN = "/admin/stores/{store_id}"
MANAGER = "/manager/stores/{store_id}"
Limit = Annotated[int, Query(ge=1, le=100)]


class Record(BaseModel):
    model_config = ConfigDict(from_attributes=True)
    id: UUID
    revision: int
    created_at: datetime


class Version(Record):
    actor_id: UUID
    reason: str


class Page[T](BaseModel):
    items: list[T]
    next_after: UUID | None


class ScheduleView(Version):
    store_id: UUID
    effective_from: date
    effective_to: date
    intervals: list[operating.IntervalInput] = []


class SchedulePage(Page[ScheduleView]):
    timezone: str


class ClosureView(Version):
    store_id: UUID
    starts_at: datetime
    ends_at: datetime
    cancelled_at: datetime | None
    cancelled_by: UUID | None
    cancellation_reason: str | None

    @computed_field
    @property
    def status(self) -> Literal["ACTIVE", "CANCELLED"]:
        return "CANCELLED" if self.cancelled_at else "ACTIVE"


class FeeRuleView(Version):
    store_id: UUID
    service_area_id: UUID
    tax_profile_id: UUID
    fee_paise: int
    currency: Literal["INR"]
    starts_at: datetime
    ends_at: datetime
    status: Literal["ACTIVE", "DISABLED"]


class TaxProfileView(Version):
    classification_id: UUID
    starts_at: datetime
    ends_at: datetime
    rate_basis_points: int
    tax_inclusive: bool


class PolicyView(Version):
    store_id: UUID
    starts_at: datetime
    ends_at: datetime
    window_minutes: int
    max_orders: int
    max_item_units: int
    status: Literal["ACTIVE", "DISABLED"]


class WindowView(Record):
    store_id: UUID
    starts_at: datetime
    ends_at: datetime
    policy_id: UUID
    status: Literal["OPEN", "SUSPENDED"]
    max_orders: int
    max_item_units: int
    held_orders: int
    committed_orders: int
    consumed_orders: int
    held_item_units: int
    committed_item_units: int
    consumed_item_units: int
    operational: bool = False


class WindowPage(BaseModel):
    items: list[WindowView]
    next_after: datetime | None


class GenerationResult(BaseModel):
    window_count: int


async def _write[T: BaseModel](
    db: Db,
    actor: Actor,
    key: UUID,
    name: str,
    body: BaseModel,
    result_type: type[T],
    execute: Callable[[], Awaitable[T]],
    *,
    permission: PermissionCode = PermissionCode.PLATFORM_RULES,
    store_id: UUID | None = None,
) -> T:
    if not await has_permission(db, actor, permission, store_id=store_id):
        raise CommandProblem(403, "DELIVERY_CONFIGURATION_DENIED")
    return await commit_command(
        db, actor.user_id, key, f"delivery:{store_id}:{name}", body, result_type, execute
    )


async def _read(db: Db, actor: Actor, store_id: UUID) -> str:
    if not await has_permission(db, actor, PermissionCode.DELIVERY_MONITOR, store_id=store_id):
        raise CommandProblem(403, "STORE_SCOPE_DENIED")
    return await store_timezone(db, store_id)


def _page[T: Record](rows: list, view: type[T], limit: int) -> Page[T]:
    return Page(
        items=[view.model_validate(row) for row in rows[:limit]],
        next_after=rows[limit - 1].id if len(rows) > limit else None,
    )


@router.post(ADMIN + "/operating-schedules", status_code=201)
async def schedule(
    store_id: UUID,
    body: operating.ScheduleInput,
    key: RequestId,
    db: Db,
    actor: Actor,
) -> ScheduleView:
    async def execute() -> ScheduleView:
        row = await operating.create_schedule(db, store_id, actor.user_id, key, body)
        view = ScheduleView.model_validate(row)
        view.intervals = body.intervals
        return view

    return await _write(
        db,
        actor,
        key,
        "schedule:create",
        body,
        ScheduleView,
        execute,
        permission=PermissionCode.PLATFORM_STORES,
        store_id=store_id,
    )


@router.get(MANAGER + "/operating-schedules")
async def schedules(
    store_id: UUID,
    db: Db,
    actor: Actor,
    after: UUID | None = None,
    limit: Limit = 25,
) -> SchedulePage:
    timezone = await _read(db, actor, store_id)
    rows = await operating.list_schedules(db, store_id, after, limit + 1)
    page = _page(rows, ScheduleView, limit)
    hours = await operating.schedule_intervals(db, [row.id for row in page.items])
    for row in page.items:
        row.intervals = hours.get(row.id, [])
    return SchedulePage(timezone=timezone, items=page.items, next_after=page.next_after)


@router.post(ADMIN + "/closures", status_code=201)
async def closure(
    store_id: UUID,
    body: EffectiveConfig,
    key: RequestId,
    db: Db,
    actor: Actor,
) -> ClosureView:
    async def execute() -> ClosureView:
        return ClosureView.model_validate(
            await operating.create_closure(db, store_id, actor.user_id, key, body)
        )

    return await _write(
        db,
        actor,
        key,
        "closure:create",
        body,
        ClosureView,
        execute,
        permission=PermissionCode.PLATFORM_STORES,
        store_id=store_id,
    )


@router.post(ADMIN + "/closures/{closure_id}/cancel")
async def cancel_closure(
    store_id: UUID,
    closure_id: UUID,
    body: ConfigBody,
    key: RequestId,
    db: Db,
    actor: Actor,
) -> ClosureView:
    async def execute() -> ClosureView:
        return ClosureView.model_validate(
            await operating.cancel_closure(db, store_id, closure_id, actor.user_id, key, body)
        )

    return await _write(
        db,
        actor,
        key,
        f"closure:{closure_id}:cancel",
        body,
        ClosureView,
        execute,
        permission=PermissionCode.PLATFORM_STORES,
        store_id=store_id,
    )


@router.get(MANAGER + "/closures")
async def closures(
    store_id: UUID,
    db: Db,
    actor: Actor,
    after: UUID | None = None,
    limit: Limit = 25,
) -> Page[ClosureView]:
    await _read(db, actor, store_id)
    return _page(await operating.list_closures(db, store_id, after, limit + 1), ClosureView, limit)


@router.post("/admin/delivery-tax-profiles", status_code=201)
async def tax_profile(
    body: taxation.TaxProfileInput,
    key: RequestId,
    db: Db,
    actor: Actor,
) -> TaxProfileView:
    async def execute() -> TaxProfileView:
        return TaxProfileView.model_validate(
            await taxation.create_profile(db, actor.user_id, key, body)
        )

    return await _write(db, actor, key, "tax-profile:create", body, TaxProfileView, execute)


@router.get("/admin/delivery-tax-profiles")
async def tax_profiles(
    db: Db,
    actor: Actor,
    after: UUID | None = None,
    limit: Limit = 25,
) -> Page[TaxProfileView]:
    if not await has_permission(db, actor, PermissionCode.PLATFORM_RULES):
        raise CommandProblem(403, "DELIVERY_CONFIGURATION_DENIED")
    return _page(await taxation.list_profiles(db, after, limit + 1), TaxProfileView, limit)


@router.post(ADMIN + "/delivery-fee-rules", status_code=201)
async def fee_rule(
    store_id: UUID,
    body: pricing.FeeInput,
    key: RequestId,
    db: Db,
    actor: Actor,
) -> FeeRuleView:
    async def execute() -> FeeRuleView:
        return FeeRuleView.model_validate(
            await pricing.create_rule(db, store_id, actor.user_id, key, body)
        )

    return await _write(
        db, actor, key, "fee-rule:create", body, FeeRuleView, execute, store_id=store_id
    )


@router.get(MANAGER + "/delivery-fee-rules")
async def fee_rules(
    store_id: UUID,
    db: Db,
    actor: Actor,
    service_area_id: UUID | None = None,
    after: UUID | None = None,
    limit: Limit = 25,
) -> Page[FeeRuleView]:
    await _read(db, actor, store_id)
    rows = await pricing.list_rules(db, store_id, service_area_id, after, limit + 1)
    return _page(rows, FeeRuleView, limit)


@router.post(ADMIN + "/capacity-policies", status_code=201)
async def capacity_policy(
    store_id: UUID,
    body: capacity.CapacityInput,
    key: RequestId,
    db: Db,
    actor: Actor,
) -> PolicyView:
    async def execute() -> PolicyView:
        return PolicyView.model_validate(
            await capacity.create_policy(db, store_id, actor.user_id, key, body)
        )

    return await _write(
        db, actor, key, "capacity-policy:create", body, PolicyView, execute, store_id=store_id
    )


@router.get(MANAGER + "/capacity-policies")
async def capacity_policies(
    store_id: UUID,
    db: Db,
    actor: Actor,
    after: UUID | None = None,
    limit: Limit = 25,
) -> Page[PolicyView]:
    await _read(db, actor, store_id)
    return _page(await capacity.list_policies(db, store_id, after, limit + 1), PolicyView, limit)


@router.post(ADMIN + "/capacity-windows/generate")
async def generate(
    store_id: UUID,
    body: EffectiveConfig,
    key: RequestId,
    db: Db,
    actor: Actor,
) -> GenerationResult:
    async def execute() -> GenerationResult:
        rows = await capacity.generate_windows(db, store_id, actor.user_id, key, body)
        return GenerationResult(window_count=len(rows))

    return await _write(
        db,
        actor,
        key,
        "capacity-windows:generate",
        body,
        GenerationResult,
        execute,
        store_id=store_id,
    )


@router.get(MANAGER + "/capacity-windows")
async def windows(
    store_id: UUID,
    db: Db,
    actor: Actor,
    after: AwareDatetime | None = None,
    limit: Limit = 25,
) -> WindowPage:
    await _read(db, actor, store_id)
    rows, operational = await capacity.current_windows(
        db, store_id, datetime.now(UTC), after, limit + 1
    )
    items = [WindowView.model_validate(row) for row in rows[:limit]]
    for row in items:
        row.operational = row.id in operational
    return WindowPage(
        items=items, next_after=rows[limit - 1].starts_at if len(rows) > limit else None
    )


@router.get(MANAGER + "/operational-availability")
async def operations(store_id: UUID, db: Db, actor: Actor) -> DeliveryEstimate:
    await _read(db, actor, store_id)
    return await manager_availability(db, store_id, datetime.now(UTC))
