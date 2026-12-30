from datetime import UTC, datetime
from typing import Annotated
from uuid import UUID

from fastapi import APIRouter, Depends, Query
from pydantic import BaseModel, Field
from sqlalchemy import delete, select

from app.core.config import settings
from app.core.problems import CommandProblem
from app.modules.catalogue.router import Actor, Db, WorkflowRoute
from app.modules.customer_support.service import historical_updates
from app.modules.identity.address_router import Customer, private_address_response
from app.modules.identity.authorization import PermissionCode
from app.modules.notifications.models import InboxNotice, PushDelivery, PushDevice
from app.modules.notifications.push import PHONE_HINTS, TITLES, notice_allowed, register_device
from app.modules.orders.router import _staff

router = APIRouter(
    route_class=WorkflowRoute,
    tags=["push notifications"],
    dependencies=[Depends(private_address_response)],
)


class DeviceInput(BaseModel):
    token: str = Field(min_length=16, max_length=4096, pattern=r"^[^\s]+$")


class NoticeView(BaseModel):
    id: UUID
    event_type: str
    title: str
    description: str | None = None
    reference: str
    resource_id: UUID | None
    store_id: UUID
    created_at: datetime
    read_at: datetime | None


class NoticePage(BaseModel):
    items: list[NoticeView]
    next_after: UUID | None


async def inbox(db, actor, app, after, limit):
    query = select(InboxNotice).where(InboxNotice.user_id == actor.user_id, InboxNotice.app == app)
    if after:
        cursor = await db.get(InboxNotice, after)
        if not cursor or cursor.user_id != actor.user_id or cursor.app != app:
            raise CommandProblem(404, "NOTIFICATION_CURSOR_NOT_FOUND")
        query = query.where(
            (InboxNotice.created_at < cursor.created_at)
            | ((InboxNotice.created_at == cursor.created_at) & (InboxNotice.id < cursor.id))
        )
    found = list(
        await db.scalars(
            query.order_by(InboxNotice.created_at.desc(), InboxNotice.id.desc()).limit(limit + 1)
        )
    )
    legacy = {}
    for notice in found[:limit]:
        if app != "CUSTOMER" or notice.event_type != "SUPPORT_CASE_UPDATED":
            continue
        parts = notice.source_key.split(":")
        if len(parts) == 4 and parts[0] == "support_case":
            try:
                legacy[notice.id] = (UUID(parts[1]), notice.created_at)
            except ValueError:
                continue
    history = await historical_updates(db, actor.user_id, set(legacy.values()))
    items = []
    for n in found[:limit]:
        if not await notice_allowed(db, n):
            continue
        key = legacy.get(n.id)
        event = history.get(key, n.event_type)
        items.append(
            NoticeView(
                id=n.id,
                event_type=event,
                title=TITLES.get(event, "Account update"),
                description=PHONE_HINTS.get(event),
                reference=n.reference,
                resource_id=key[0] if key in history else n.resource_id,
                store_id=n.store_id,
                created_at=n.created_at,
                read_at=n.read_at,
            )
        )
    return NoticePage(
        items=items,
        next_after=found[limit - 1].id if len(found) > limit else None,
    )


async def mark(db, actor, app, notice_id):
    notice = await db.get(InboxNotice, notice_id, with_for_update=True)
    if (
        not notice
        or notice.user_id != actor.user_id
        or notice.app != app
        or not await notice_allowed(db, notice)
    ):
        raise CommandProblem(404, "NOTIFICATION_NOT_FOUND")
    if notice.read_at is None:
        notice.read_at = datetime.now(UTC)
    await db.commit()
    return {"ok": True}


async def register(db, actor, app, body):
    await register_device(db, actor, app, body.token)
    await db.commit()
    return {"ok": True}


async def unregister(db, actor, app):
    await db.execute(
        delete(PushDevice).where(
            PushDevice.user_id == actor.user_id,
            PushDevice.session_id == actor.session_id,
            PushDevice.app == app,
        )
    )
    await db.commit()
    return {"ok": True}


Limit = Annotated[int, Query(ge=1, le=100)]


@router.put("/customer/push-device")
async def customer_register(db: Db, actor: Customer, body: DeviceInput):
    return await register(db, actor, "CUSTOMER", body)


@router.delete("/customer/push-device")
async def customer_unregister(db: Db, actor: Customer):
    return await unregister(db, actor, "CUSTOMER")


@router.get("/customer/inbox")
async def customer_notices(
    db: Db, actor: Customer, after: UUID | None = None, limit: Limit = 25
) -> NoticePage:
    return await inbox(db, actor, "CUSTOMER", after, limit)


@router.put("/customer/inbox/{notice_id}/read")
async def customer_read(db: Db, actor: Customer, notice_id: UUID):
    return await mark(db, actor, "CUSTOMER", notice_id)


@router.put("/staff/push-device")
async def staff_register(db: Db, actor: Actor, body: DeviceInput):
    return await register(db, actor, "STAFF", body)


@router.delete("/staff/push-device")
async def staff_unregister(db: Db, actor: Actor):
    return await unregister(db, actor, "STAFF")


@router.get("/staff/inbox")
async def staff_notices(
    db: Db, actor: Actor, after: UUID | None = None, limit: Limit = 25
) -> NoticePage:
    return await inbox(db, actor, "STAFF", after, limit)


@router.put("/staff/inbox/{notice_id}/read")
async def staff_read(db: Db, actor: Actor, notice_id: UUID):
    return await mark(db, actor, "STAFF", notice_id)


class PushMonitor(BaseModel):
    id: UUID
    event_type: str
    state: str
    attempts: int
    last_error: str | None
    next_at: datetime


@router.get("/manager/stores/{store_id}/push-deliveries")
async def push_monitor(
    db: Db, actor: Actor, store_id: UUID, limit: Limit = 25
) -> list[PushMonitor]:
    await _staff(db, actor, PermissionCode.FULFILMENT_MONITOR, store_id)
    rows = await db.execute(
        select(PushDelivery, InboxNotice.event_type)
        .join(InboxNotice, InboxNotice.id == PushDelivery.notice_id)
        .where(InboxNotice.store_id == store_id)
        .order_by(PushDelivery.next_at.desc(), PushDelivery.id)
        .limit(limit)
    )
    return [
        PushMonitor(
            id=r.id,
            event_type=event,
            state=r.state,
            attempts=r.attempts,
            last_error=r.last_error,
            next_at=r.next_at,
        )
        for r, event in rows
    ]


@router.get("/manager/stores/{store_id}/push-status")
async def push_status(db: Db, actor: Actor, store_id: UUID):
    await _staff(db, actor, PermissionCode.FULFILMENT_MONITOR, store_id)
    return {"provider": settings.notification_push_provider}
