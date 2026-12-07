from datetime import datetime
from typing import Annotated
from uuid import UUID

from fastapi import APIRouter, Depends, Query
from pydantic import BaseModel, ConfigDict
from sqlalchemy import select

from app.core.problems import CommandProblem
from app.modules.audit.models import AuditEvent
from app.modules.catalogue.router import READ_ERRORS, Actor, Db, WorkflowRoute
from app.modules.identity.address_router import private_address_response
from app.modules.identity.authorization import PermissionCode, has_permission

router = APIRouter(
    prefix="/admin",
    route_class=WorkflowRoute,
    tags=["audit"],
    responses=READ_ERRORS,
    dependencies=[Depends(private_address_response)],
)


class AuditSummary(BaseModel):
    model_config = ConfigDict(from_attributes=True)
    id: UUID
    occurred_at: datetime
    action: str
    outcome: str
    target_type: str
    target_id: UUID
    actor_user_id: UUID | None
    store_id: UUID | None
    request_id: UUID


class AuditPage(BaseModel):
    items: list[AuditSummary]
    next_after: UUID | None


@router.get("/audit-events")
async def audit_events(
    db: Db,
    actor: Actor,
    store_id: UUID | None = None,
    actor_id: UUID | None = None,
    request_id: UUID | None = None,
    action: Annotated[str | None, Query(max_length=64)] = None,
    after: UUID | None = None,
    limit: Annotated[int, Query(ge=1, le=100)] = 30,
) -> AuditPage:
    if not await has_permission(db, actor, PermissionCode.PLATFORM_USERS):
        raise CommandProblem(403, "AUDIT_SCOPE_DENIED")
    condition = select(AuditEvent)
    for field, value in (
        (AuditEvent.store_id, store_id),
        (AuditEvent.actor_user_id, actor_id),
        (AuditEvent.request_id, request_id),
        (AuditEvent.action, action),
    ):
        if value is not None:
            condition = condition.where(field == value)
    if after:
        cursor = await db.get(AuditEvent, after)
        if not cursor:
            raise CommandProblem(422, "INVALID_AUDIT_CURSOR")
        condition = condition.where(
            (AuditEvent.occurred_at < cursor.occurred_at)
            | ((AuditEvent.occurred_at == cursor.occurred_at) & (AuditEvent.id < cursor.id))
        )
    rows = list(
        await db.scalars(
            condition.order_by(AuditEvent.occurred_at.desc(), AuditEvent.id.desc()).limit(limit + 1)
        )
    )
    return AuditPage(
        items=[AuditSummary.model_validate(row) for row in rows[:limit]],
        next_after=rows[limit - 1].id if len(rows) > limit else None,
    )
