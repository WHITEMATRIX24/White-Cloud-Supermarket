from dataclasses import dataclass
from datetime import UTC, datetime, timedelta
from uuid import UUID, uuid4

from sqlalchemy import or_, select
from sqlalchemy.ext.asyncio import AsyncSession

from app.core.config import settings
from app.modules.identity.customer_models import CustomerProfile
from app.modules.notifications.models import (
    NotificationAttempt,
    NotificationRecord,
    NotificationTemplate,
    OutboxEvent,
)
from app.modules.notifications.providers import NotificationFailure, SmsProvider

LEASE_DURATION = timedelta(minutes=1)


@dataclass(frozen=True)
class Work:
    event_id: UUID
    lease_id: UUID
    notification_id: UUID
    phone: str
    template: str
    variables: dict[str, str]


async def _claim(db: AsyncSession, provider: SmsProvider, at: datetime) -> tuple[bool, Work | None]:
    result = await db.scalar(
        select(OutboxEvent)
        .where(
            or_(
                (OutboxEvent.state == "PENDING") & (OutboxEvent.next_at <= at),
                (OutboxEvent.state == "LEASED") & (OutboxEvent.leased_until <= at),
            )
        )
        .order_by(OutboxEvent.next_at, OutboxEvent.id)
        .limit(1)
        .with_for_update(skip_locked=True)
    )
    if result is None:
        return False, None
    if result.event_type == "DELIVERY_RESCHEDULED":
        _finish(result, at, "DONE", None)
        return True, None
    existing = await db.scalar(
        select(NotificationRecord).where(
            NotificationRecord.event_id == result.id, NotificationRecord.channel == "SMS"
        )
    )
    if result.state == "LEASED" and existing and provider.name == "msg91":
        existing.state = "REVIEW"
        _finish(result, at, "DEAD", "SMS_SUBMISSION_UNCERTAIN")
        return True, None
    if result.attempts >= settings.notification_max_attempts * (result.replays + 1):
        if existing:
            existing.state = "FAILED"
        _finish(result, at, "DEAD", "NOTIFICATION_ATTEMPT_LIMIT")
        return True, None
    result.attempts += 1
    template = await db.scalar(
        select(NotificationTemplate)
        .where(
            NotificationTemplate.event_type == result.event_type,
            NotificationTemplate.channel == "SMS",
        )
        .order_by(NotificationTemplate.revision.desc())
        .limit(1)
    )
    customer = await db.get(CustomerProfile, result.customer_id)
    if template is None or customer is None:
        _retry(result, at, "NOTIFICATION_TEMPLATE_OR_RECIPIENT_MISSING")
        return True, None
    if existing and existing.provider != provider.name:
        existing.state = "REVIEW"
        _finish(result, at, "DEAD", "NOTIFICATION_PROVIDER_CHANGED")
        return True, None
    if existing is None:
        existing = NotificationRecord(
            id=uuid4(),
            event_id=result.id,
            template_id=template.id,
            channel="SMS",
            provider=provider.name,
        )
        db.add(existing)
    else:
        template = await db.get(NotificationTemplate, existing.template_id)
    result.state = "LEASED"
    result.lease_id = uuid4()
    result.leased_until = at + LEASE_DURATION
    return True, Work(
        result.id,
        result.lease_id,
        existing.id,
        customer.phone_e164,
        template.template_ref,
        {"VAR1": result.payload["public_ref"]},
    )


def _finish(event: OutboxEvent, at: datetime, state: str, reason: str | None) -> None:
    event.state = state
    event.last_error = reason
    event.lease_id = None
    event.leased_until = None
    event.finished_at = at if state in {"DONE", "DEAD"} else None


def _retry(event: OutboxEvent, at: datetime, error: str) -> None:
    if event.attempts >= settings.notification_max_attempts * (event.replays + 1):
        _finish(event, at, "DEAD", error)
    else:
        _finish(event, at, "PENDING", error)
        event.next_at = at + timedelta(seconds=30 * 2 ** min(event.attempts - 1, 6))


async def _acknowledge(
    db: AsyncSession,
    work: Work,
    at: datetime,
    reference: str | None,
    failure: NotificationFailure | None,
) -> None:
    event = await db.get(OutboxEvent, work.event_id, with_for_update=True)
    if event.state != "LEASED" or event.lease_id != work.lease_id:
        return
    record = await db.get(NotificationRecord, work.notification_id, with_for_update=True)
    if failure is None:
        record.provider_reference = reference
        record.state = "SUBMITTED"
        _finish(event, at, "DONE", None)
        outcome = "SUBMITTED"
    elif failure.retryable:
        _retry(event, at, failure.code)
        record.state = "FAILED" if event.state == "DEAD" else "PENDING"
        outcome = "RETRYABLE_FAILURE"
    else:
        record.state = "REVIEW"
        _finish(event, at, "DEAD", failure.code)
        outcome = "REVIEW"
    db.add(
        NotificationAttempt(
            notification_id=record.id,
            number=event.attempts,
            outcome=outcome,
            error_code=failure.code if failure else None,
        )
    )


async def send_notifications(session_factory, provider: SmsProvider, limit: int = 25) -> int:
    submitted = 0
    for _ in range(limit):
        async with session_factory.begin() as db:
            available, work = await _claim(db, provider, datetime.now(UTC))
        if not available:
            break
        if work is None:
            continue
        try:
            reference = await provider.send(
                work.phone, work.template, work.variables, work.notification_id
            )
        except NotificationFailure as error:
            async with session_factory.begin() as db:
                await _acknowledge(db, work, datetime.now(UTC), None, error)
        else:
            async with session_factory.begin() as db:
                await _acknowledge(db, work, datetime.now(UTC), reference, None)
            submitted += 1
    return submitted
