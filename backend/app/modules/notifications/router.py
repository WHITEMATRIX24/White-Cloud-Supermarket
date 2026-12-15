from datetime import UTC, datetime
from hashlib import sha256
from hmac import compare_digest
from typing import Annotated, Literal
from uuid import UUID

from fastapi import APIRouter, Depends, Header
from pydantic import BaseModel, ConfigDict, Field
from sqlalchemy import func, select
from sqlalchemy.dialects.postgresql import insert

from app.core.config import settings
from app.core.idempotency import commit_command
from app.core.problems import CommandProblem
from app.modules.audit.service import record_event
from app.modules.catalogue.router import WRITE_ERRORS, Actor, Db, RequestId, WorkflowRoute
from app.modules.identity.address_router import Customer, private_address_response
from app.modules.identity.authorization import PermissionCode
from app.modules.notifications.models import (
    NotificationAttempt,
    NotificationPreference,
    NotificationRecord,
    NotificationTemplate,
    OutboxEvent,
)
from app.modules.orders.carts import Body
from app.modules.orders.router import Limit, _staff

router = APIRouter(
    route_class=WorkflowRoute,
    responses=WRITE_ERRORS,
    tags=["notifications"],
    dependencies=[Depends(private_address_response)],
)
Channel = Literal["SMS", "PUSH", "EMAIL"]


class TemplateInput(Body):
    event_type: str = Field(pattern=r"^[A-Z][A-Z_]{2,47}$")
    channel: Channel
    template_ref: str = Field(pattern=r"^[A-Za-z0-9_-]{3,96}$")
    expected_revision: int = Field(strict=True, ge=0)


class TemplateView(BaseModel):
    model_config = ConfigDict(from_attributes=True)
    id: UUID
    event_type: str
    channel: Channel
    revision: int


class OutboxView(BaseModel):
    model_config = ConfigDict(from_attributes=True)
    id: UUID
    event_type: str
    aggregate_id: UUID
    state: str
    attempts: int
    replays: int
    next_at: datetime
    finished_at: datetime | None
    last_error: str | None


class AttemptSummary(BaseModel):
    model_config = ConfigDict(from_attributes=True)
    number: int
    outcome: str
    error_code: str | None
    created_at: datetime


class NotificationSummary(BaseModel):
    channel: str
    provider: str
    state: str
    attempts: list[AttemptSummary]


class OutboxDetail(OutboxView):
    created_at: datetime
    notices: list[NotificationSummary]


class ReplayInput(Body):
    verified_unsent: Literal[True]
    reason: str = Field(min_length=8, max_length=300)


class PreferenceInput(Body):
    optional_enabled: bool = Field(strict=True)


class PreferenceView(PreferenceInput):
    channel: Channel


class Msg91Report(BaseModel):
    request_id: str = Field(alias="requestId", pattern=r"^[A-Za-z0-9]{1,128}$")
    correlation_id: UUID = Field(alias="CRQID")
    sender_id: str = Field(alias="senderId", max_length=32)
    status: Literal["0", "1", "2", "9", "16", "17", "20", "25"]


@router.post("/admin/notification-templates", status_code=201)
async def approve_template(
    body: TemplateInput, key: RequestId, db: Db, actor: Actor
) -> TemplateView:
    await _staff(db, actor, PermissionCode.PLATFORM_RULES)

    async def execute() -> TemplateView:
        digest = sha256(f"notification:{body.event_type}:{body.channel}".encode()).digest()
        lock = int.from_bytes(digest[:8], "big", signed=True)
        await db.execute(select(func.pg_advisory_xact_lock(lock)))
        current = await db.scalar(
            select(func.coalesce(func.max(NotificationTemplate.revision), 0)).where(
                NotificationTemplate.event_type == body.event_type,
                NotificationTemplate.channel == body.channel,
            )
        )
        if current != body.expected_revision:
            raise CommandProblem(409, "NOTIFICATION_TEMPLATE_REVISION_CONFLICT")
        template = NotificationTemplate(
            event_type=body.event_type,
            channel=body.channel,
            revision=current + 1,
            approved_by=actor.user_id,
            template_ref=body.template_ref,
        )
        db.add(template)
        await db.flush()
        record_event(
            db,
            action="notification.template.approve",
            outcome="SUCCESS",
            target_type="notification_template",
            target_id=template.id,
            actor_user_id=actor.user_id,
            request_id=key,
        )
        return TemplateView.model_validate(template)

    return await commit_command(
        db,
        actor.user_id,
        key,
        f"notification:template:{body.event_type}:{body.channel}",
        body,
        TemplateView,
        execute,
    )


@router.get("/manager/stores/{store_id}/notification-outbox")
async def store_outbox(
    store_id: UUID,
    db: Db,
    actor: Actor,
    limit: Limit = 25,
    state: Literal["PENDING", "LEASED", "DONE", "DEAD"] | None = "DEAD",
) -> list[OutboxView]:
    await _staff(db, actor, PermissionCode.FULFILMENT_MONITOR, store_id)
    query = select(OutboxEvent).where(OutboxEvent.store_id == store_id)
    if state is not None:
        query = query.where(OutboxEvent.state == state)
    rows = await db.scalars(query.order_by(OutboxEvent.next_at, OutboxEvent.id).limit(limit))
    return [OutboxView.model_validate(row) for row in rows]


@router.get("/manager/stores/{store_id}/notification-outbox/{event_id}")
async def outbox_detail(store_id: UUID, event_id: UUID, db: Db, actor: Actor) -> OutboxDetail:
    await _staff(db, actor, PermissionCode.FULFILMENT_MONITOR, store_id)
    event = await db.get(OutboxEvent, event_id)
    if event is None or event.store_id != store_id:
        raise CommandProblem(404, "OUTBOX_EVENT_NOT_FOUND")
    records = await db.execute(
        select(NotificationRecord, NotificationAttempt)
        .outerjoin(
            NotificationAttempt, NotificationAttempt.notification_id == NotificationRecord.id
        )
        .where(NotificationRecord.event_id == event.id)
        .order_by(NotificationRecord.channel, NotificationAttempt.number)
    )
    notices: dict[UUID, NotificationSummary] = {}
    for record, attempt in records:
        if record.id not in notices:
            notices[record.id] = NotificationSummary(
                channel=record.channel,
                provider=record.provider,
                state=record.state,
                attempts=[],
            )
        if attempt:
            notices[record.id].attempts.append(AttemptSummary.model_validate(attempt))
    return OutboxDetail(
        **OutboxView.model_validate(event).model_dump(),
        created_at=event.created_at,
        notices=list(notices.values()),
    )


@router.get("/admin/notification-templates")
async def list_templates(db: Db, actor: Actor, limit: Limit = 25) -> list[TemplateView]:
    await _staff(db, actor, PermissionCode.PLATFORM_RULES)
    rows = await db.scalars(
        select(NotificationTemplate)
        .order_by(
            NotificationTemplate.event_type,
            NotificationTemplate.channel,
            NotificationTemplate.revision.desc(),
        )
        .limit(limit)
    )
    return [TemplateView.model_validate(row) for row in rows]


@router.post("/admin/stores/{store_id}/notification-outbox/{event_id}/replay")
async def replay(
    store_id: UUID, event_id: UUID, body: ReplayInput, key: RequestId, db: Db, actor: Actor
) -> OutboxView:
    await _staff(db, actor, PermissionCode.PLATFORM_RULES, store_id)

    async def execute() -> OutboxView:
        event = await db.get(OutboxEvent, event_id, with_for_update=True)
        if event is None or event.store_id != store_id:
            raise CommandProblem(404, "OUTBOX_EVENT_NOT_FOUND")
        if event.state != "DEAD":
            raise CommandProblem(409, "OUTBOX_REPLAY_REQUIRES_DEAD_LETTER")
        record = await db.scalar(
            select(NotificationRecord).where(
                NotificationRecord.event_id == event.id, NotificationRecord.channel == "SMS"
            )
        )
        if record:
            if record.provider_reference is not None or record.state == "DELIVERED":
                raise CommandProblem(409, "NOTIFICATION_ALREADY_SUBMITTED")
            record.state = "PENDING"
        event.replays += 1
        event.state = "PENDING"
        event.next_at = datetime.now(UTC)
        event.finished_at = None
        record_event(
            db,
            action="notification.outbox.replay",
            outcome="SUCCESS",
            target_type="outbox_event",
            target_id=event.id,
            actor_user_id=actor.user_id,
            store_id=store_id,
            request_id=key,
            facts={"reason": body.reason},
        )
        return OutboxView.model_validate(event)

    return await commit_command(
        db, actor.user_id, key, f"notification:outbox:{event_id}:replay", body, OutboxView, execute
    )


@router.get("/customer/notification-preferences")
async def preferences(db: Db, actor: Customer) -> list[PreferenceView]:
    rows = await db.execute(
        select(NotificationPreference.channel, NotificationPreference.optional_enabled).where(
            NotificationPreference.customer_id == actor.user_id
        )
    )
    current = dict(rows.all())
    return [
        PreferenceView(channel=channel, optional_enabled=current.get(channel, False))
        for channel in ("SMS", "PUSH", "EMAIL")
    ]


CustomerEvent = Literal[
    "DELIVERY_RESCHEDULED",
    "ORDER_CONFIRMED",
    "ORDER_DISPATCHED",
    "DELIVERY_FAILED",
    "ORDER_CANCELLED",
    "PAYMENT_PAID",
    "REFUND_INITIATED",
    "REFUND_SETTLED",
]
CUSTOMER_EVENTS = (
    "DELIVERY_RESCHEDULED",
    "ORDER_CONFIRMED",
    "ORDER_DISPATCHED",
    "DELIVERY_FAILED",
    "ORDER_CANCELLED",
    "PAYMENT_PAID",
    "REFUND_INITIATED",
    "REFUND_SETTLED",
)


class CustomerNotice(BaseModel):
    id: UUID
    event_type: CustomerEvent
    created_at: datetime
    public_ref: str
    order_id: UUID | None


class CustomerNotices(BaseModel):
    items: list[CustomerNotice]
    next_after: UUID | None


@router.get("/customer/notifications")
async def customer_inbox(
    db: Db, actor: Customer, after: UUID | None = None, limit: Limit = 25
) -> CustomerNotices:
    query = select(OutboxEvent).where(
        OutboxEvent.customer_id == actor.user_id, OutboxEvent.event_type.in_(CUSTOMER_EVENTS)
    )
    if after:
        cursor = await db.get(OutboxEvent, after)
        if (
            cursor is None
            or cursor.customer_id != actor.user_id
            or cursor.event_type not in CUSTOMER_EVENTS
        ):
            raise CommandProblem(404, "NOTIFICATION_CURSOR_NOT_FOUND")
        query = query.where(
            (OutboxEvent.created_at < cursor.created_at)
            | ((OutboxEvent.created_at == cursor.created_at) & (OutboxEvent.id < cursor.id))
        )
    rows = list(
        await db.scalars(
            query.order_by(OutboxEvent.created_at.desc(), OutboxEvent.id.desc()).limit(limit + 1)
        )
    )
    return CustomerNotices(
        items=[
            CustomerNotice(
                id=row.id,
                event_type=row.event_type,
                public_ref=row.payload["public_ref"],
                created_at=row.created_at,
                order_id=row.aggregate_id if row.aggregate_type == "order" else None,
            )
            for row in rows[:limit]
        ],
        next_after=rows[limit - 1].id if len(rows) > limit else None,
    )


@router.put("/customer/notification-preferences/{channel}")
async def preference(
    channel: Channel, body: PreferenceInput, db: Db, actor: Customer
) -> PreferenceView:
    await db.execute(
        insert(NotificationPreference)
        .values(customer_id=actor.user_id, channel=channel, optional_enabled=body.optional_enabled)
        .on_conflict_do_update(
            index_elements=[NotificationPreference.customer_id, NotificationPreference.channel],
            set_={"optional_enabled": body.optional_enabled},
        )
    )
    await db.commit()
    return PreferenceView(channel=channel, optional_enabled=body.optional_enabled)


@router.post("/notifications/webhooks/msg91", status_code=202)
async def sms_report(
    body: Msg91Report,
    db: Db,
    token: Annotated[str | None, Header(alias="X-SMS-Callback-Token", max_length=512)] = None,
) -> dict[str, bool]:
    secret = settings.msg91_callback_token
    expected = secret.get_secret_value().encode() if secret is not None else b""
    if len(expected) < 32 or not token or not compare_digest(expected, token.encode()):
        raise CommandProblem(401, "NOTIFICATION_CALLBACK_UNVERIFIED")
    if body.sender_id.casefold() != (settings.msg91_sender_header or "").casefold():
        raise CommandProblem(403, "NOTIFICATION_SENDER_MISMATCH")
    record = await db.get(NotificationRecord, body.correlation_id, with_for_update=True)
    if record and record.provider == "msg91" and record.provider_reference == body.request_id:
        if body.status == "1":
            record.state = "DELIVERED"
        elif body.status != "0" and record.state != "DELIVERED":
            record.state = "FAILED"
        await db.commit()
    return {"received": True}
