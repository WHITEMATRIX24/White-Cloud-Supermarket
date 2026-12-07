from datetime import datetime
from typing import Annotated
from uuid import UUID
from zoneinfo import ZoneInfo, ZoneInfoNotFoundError

from fastapi import APIRouter, Depends, Query
from pydantic import BaseModel, ConfigDict, Field, StringConstraints, field_validator
from sqlalchemy import select
from sqlalchemy.dialects.postgresql import insert

from app.core.idempotency import commit_command
from app.core.problems import CommandProblem
from app.modules.audit.models import AuditEvent
from app.modules.audit.service import record_event
from app.modules.catalogue.router import WRITE_ERRORS, Actor, Db, RequestId, WorkflowRoute
from app.modules.identity.address_router import private_address_response
from app.modules.identity.authorization import PermissionCode, has_permission
from app.modules.platform.lifecycle import StoreReadiness, activation_gaps, deactivation_blockers
from app.modules.platform.models import (
    LegalEntity,
    ServiceArea,
    ServiceAreaPostalCode,
    Store,
    StoreServiceArea,
)
from app.modules.platform.serviceability import POSTAL_CODE_PATTERN
from app.modules.platform.stores import lock_operating_store

router = APIRouter(
    prefix="/admin/platform",
    route_class=WorkflowRoute,
    responses=WRITE_ERRORS,
    tags=["platform administration"],
    dependencies=[Depends(private_address_response)],
)
Limit = Annotated[int, Query(ge=1, le=200)]
Name = Annotated[str, StringConstraints(strip_whitespace=True, min_length=1, max_length=200)]
Code = Annotated[str, StringConstraints(pattern=r"^[A-Z0-9][A-Z0-9_-]{0,31}$")]


class NamedView(BaseModel):
    id: UUID
    code: str
    name: str
    is_active: bool


class StoreView(NamedView):
    legal_entity_id: UUID
    timezone: str


class PlatformPage[T](BaseModel):
    items: list[T]
    next_after: UUID | None


class Change(BaseModel):
    model_config = ConfigDict(extra="forbid")
    reason: Annotated[str, StringConstraints(strip_whitespace=True, min_length=3, max_length=160)]


class NamedInput(Change):
    code: Code
    name: Name


class StoreInput(NamedInput):
    legal_entity_id: UUID
    timezone: str = Field(min_length=1, max_length=64)

    @field_validator("timezone")
    @classmethod
    def valid_timezone(cls, value: str) -> str:
        try:
            ZoneInfo(value)
        except (ValueError, ZoneInfoNotFoundError) as error:
            raise ValueError("Use a valid IANA time zone") from error
        return value


class CoverageInput(Change):
    service_area_id: UUID
    postal_code: str = Field(pattern=POSTAL_CODE_PATTERN)
    priority: int = Field(default=0, ge=0, le=1_000_000, strict=True)


class CoverageView(BaseModel):
    store_id: UUID
    service_area_id: UUID
    postal_code: str
    priority: int


async def _authorize(db: Db, actor: Actor) -> None:
    if not await has_permission(db, actor, PermissionCode.PLATFORM_STORES):
        raise CommandProblem(403, "PLATFORM_SCOPE_DENIED")


def _named(row) -> NamedView:
    return NamedView(
        id=row.id,
        code=row.code,
        name=row.legal_name if isinstance(row, LegalEntity) else row.name,
        is_active=row.is_active,
    )


def _store(row: Store) -> StoreView:
    return StoreView(
        **_named(row).model_dump(), legal_entity_id=row.legal_entity_id, timezone=row.timezone
    )


async def _page(db, model, after, limit, view):
    query = select(model).order_by(model.id).limit(limit + 1)
    if after:
        query = query.where(model.id > after)
    rows = list(await db.scalars(query))
    return PlatformPage(
        items=[view(row) for row in rows[:limit]],
        next_after=rows[limit - 1].id if len(rows) > limit else None,
    )


async def _create(db, actor, key, body, model, values, view):
    async def execute():
        row = await db.scalar(
            insert(model)
            .values(**values)
            .on_conflict_do_nothing(index_elements=[model.code])
            .returning(model)
        )
        if row is None:
            raise CommandProblem(409, "PLATFORM_CODE_EXISTS")
        record_event(
            db,
            action=f"platform.{model.__tablename__}.create",
            outcome="SUCCESS",
            target_type=model.__tablename__,
            target_id=row.id,
            actor_user_id=actor.user_id,
            store_id=row.id if isinstance(row, Store) else None,
            request_id=key,
            facts={"code": row.code, "reason": body.reason},
        )
        return (_store if isinstance(row, Store) else _named)(row)

    return await commit_command(
        db, actor.user_id, key, f"platform:create:{model.__tablename__}", body, view, execute
    )


@router.get("/stores")
async def list_stores(
    db: Db, actor: Actor, after: UUID | None = None, limit: Limit = 50
) -> PlatformPage[StoreView]:
    await _authorize(db, actor)
    return await _page(db, Store, after, limit, _store)


@router.post("/stores", status_code=201)
async def create_store(body: StoreInput, key: RequestId, db: Db, actor: Actor) -> StoreView:
    await _authorize(db, actor)
    if not await db.get(LegalEntity, body.legal_entity_id):
        raise CommandProblem(404, "LEGAL_ENTITY_NOT_FOUND")
    return await _create(
        db,
        actor,
        key,
        body,
        Store,
        body.model_dump(exclude={"reason"}) | {"is_active": False},
        StoreView,
    )


class LifecycleChange(Change):
    expected_active: bool
    active: bool


class LifecycleEvent(BaseModel):
    occurred_at: datetime
    actor_user_id: UUID | None
    request_id: UUID
    reason: str | None
    active: bool | None


@router.get("/stores/{target_store_id}/lifecycle")
async def store_readiness(target_store_id: UUID, db: Db, actor: Actor) -> StoreReadiness:
    await _authorize(db, actor)
    store = await db.get(Store, target_store_id)
    if store is None:
        raise CommandProblem(404, "STORE_NOT_FOUND")
    return StoreReadiness(
        active=store.is_active,
        activation_missing=await activation_gaps(db, store),
        deactivation_blockers=await deactivation_blockers(db, store.id),
    )


@router.get("/stores/{target_store_id}/lifecycle/history")
async def store_lifecycle_history(
    target_store_id: UUID, db: Db, actor: Actor, limit: Limit = 50
) -> list[LifecycleEvent]:
    await _authorize(db, actor)
    rows = await db.scalars(
        select(AuditEvent)
        .where(
            AuditEvent.store_id == target_store_id,
            AuditEvent.action == "platform.store.lifecycle",
        )
        .order_by(AuditEvent.occurred_at.desc(), AuditEvent.id)
        .limit(limit)
    )
    return [
        LifecycleEvent(
            occurred_at=row.occurred_at,
            actor_user_id=row.actor_user_id,
            request_id=row.request_id,
            reason=row.facts.get("reason"),
            active=row.facts.get("active"),
        )
        for row in rows
    ]


@router.post("/stores/{target_store_id}/lifecycle")
async def change_store_lifecycle(
    target_store_id: UUID, body: LifecycleChange, key: RequestId, db: Db, actor: Actor
) -> StoreView:
    await _authorize(db, actor)

    async def execute():
        store = await lock_operating_store(db, target_store_id)
        if store.is_active != body.expected_active or store.is_active == body.active:
            raise CommandProblem(409, "STORE_STATUS_CHANGED")
        if body.active:
            gaps = await activation_gaps(db, store)
            if gaps:
                raise CommandProblem(409, "STORE_ACTIVATION_INCOMPLETE", *gaps)
        else:
            blockers = await deactivation_blockers(db, store.id)
            if blockers:
                raise CommandProblem(
                    409,
                    "STORE_HAS_OUTSTANDING_WORK",
                    *(f"{code}={value}" for code, value in blockers.items()),
                )
        store.is_active = body.active
        record_event(
            db,
            action="platform.store.lifecycle",
            outcome="SUCCESS",
            target_type="stores",
            target_id=store.id,
            store_id=store.id,
            actor_user_id=actor.user_id,
            request_id=key,
            facts={"reason": body.reason, "active": body.active},
        )
        return _store(store)

    return await commit_command(
        db, actor.user_id, key, f"platform:lifecycle:{target_store_id}", body, StoreView, execute
    )


@router.get("/legal-entities")
async def list_entities(
    db: Db, actor: Actor, after: UUID | None = None, limit: Limit = 50
) -> PlatformPage[NamedView]:
    await _authorize(db, actor)
    return await _page(db, LegalEntity, after, limit, _named)


@router.post("/legal-entities", status_code=201)
async def create_entity(body: NamedInput, key: RequestId, db: Db, actor: Actor) -> NamedView:
    await _authorize(db, actor)
    return await _create(
        db, actor, key, body, LegalEntity, {"code": body.code, "legal_name": body.name}, NamedView
    )


@router.get("/service-areas")
async def list_areas(
    db: Db, actor: Actor, after: UUID | None = None, limit: Limit = 50
) -> PlatformPage[NamedView]:
    await _authorize(db, actor)
    return await _page(db, ServiceArea, after, limit, _named)


@router.post("/service-areas", status_code=201)
async def create_area(body: NamedInput, key: RequestId, db: Db, actor: Actor) -> NamedView:
    await _authorize(db, actor)
    return await _create(
        db, actor, key, body, ServiceArea, {"code": body.code, "name": body.name}, NamedView
    )


@router.get("/stores/{store_id}/coverage")
async def list_coverage(
    store_id: UUID, db: Db, actor: Actor, limit: Limit = 100
) -> list[CoverageView]:
    await _authorize(db, actor)
    rows = await db.execute(
        select(StoreServiceArea, ServiceAreaPostalCode.postal_code)
        .join(
            ServiceAreaPostalCode,
            ServiceAreaPostalCode.service_area_id == StoreServiceArea.service_area_id,
        )
        .where(StoreServiceArea.store_id == store_id, StoreServiceArea.is_active)
        .order_by(
            StoreServiceArea.priority,
            ServiceAreaPostalCode.postal_code,
            StoreServiceArea.service_area_id,
        )
        .limit(limit)
    )
    return [
        CoverageView(
            store_id=store_id,
            service_area_id=row.service_area_id,
            postal_code=postal,
            priority=row.priority,
        )
        for row, postal in rows
    ]


@router.post("/stores/{store_id}/coverage", status_code=201)
async def add_coverage(
    store_id: UUID, body: CoverageInput, key: RequestId, db: Db, actor: Actor
) -> CoverageView:
    await _authorize(db, actor)

    async def execute() -> CoverageView:
        await lock_operating_store(db, store_id)
        area = await db.get(ServiceArea, body.service_area_id)
        if area is None or not area.is_active:
            raise CommandProblem(404, "SERVICE_AREA_NOT_FOUND")
        mapping = await db.get(StoreServiceArea, (store_id, area.id))
        if mapping and (not mapping.is_active or mapping.priority != body.priority):
            raise CommandProblem(409, "COVERAGE_CONFIGURATION_CONFLICT")
        if not mapping:
            db.add(
                StoreServiceArea(store_id=store_id, service_area_id=area.id, priority=body.priority)
            )
        await db.execute(
            insert(ServiceAreaPostalCode)
            .values(service_area_id=area.id, postal_code=body.postal_code)
            .on_conflict_do_nothing()
        )
        record_event(
            db,
            action="platform.serviceability.add",
            outcome="SUCCESS",
            target_type="service_area",
            target_id=area.id,
            actor_user_id=actor.user_id,
            store_id=store_id,
            request_id=key,
            facts={"postal_code": body.postal_code, "reason": body.reason},
        )
        return CoverageView(
            store_id=store_id,
            service_area_id=area.id,
            postal_code=body.postal_code,
            priority=body.priority,
        )

    return await commit_command(
        db, actor.user_id, key, f"platform:coverage:{store_id}", body, CoverageView, execute
    )
