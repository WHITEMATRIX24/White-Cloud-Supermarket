from collections import defaultdict
from dataclasses import dataclass
from datetime import UTC, date, datetime, time, timedelta
from typing import Annotated, Self
from uuid import UUID
from zoneinfo import ZoneInfo, ZoneInfoNotFoundError

from pydantic import BaseModel, ConfigDict, Field, StringConstraints, model_validator
from sqlalchemy import func, select
from sqlalchemy.ext.asyncio import AsyncSession

from app.core.effective import ConfigBody, EffectiveConfig, next_revision
from app.core.problems import CommandProblem
from app.modules.audit.service import record_event
from app.modules.platform.operating_models import OperatingHours, StoreClosure, StoreSchedule
from app.modules.platform.stores import lock_operating_store

ClockTime = Annotated[str, StringConstraints(pattern=r"^(?:[01][0-9]|2[0-3]):[0-5][0-9]$")]
ClosingTime = Annotated[
    str, StringConstraints(pattern=r"^(?:(?:[01][0-9]|2[0-3]):[0-5][0-9]|24:00)$")
]


def _minute(value: str) -> int:
    hour, minute = value.split(":")
    return int(hour) * 60 + int(minute)


class IntervalInput(BaseModel):
    model_config = ConfigDict(extra="forbid")
    weekday: int = Field(strict=True, ge=0, le=6)
    opens_at: ClockTime
    closes_at: ClosingTime


class ScheduleInput(ConfigBody):
    effective_from: date
    effective_to: date
    intervals: list[IntervalInput] = Field(max_length=100)

    @model_validator(mode="after")
    def check_hours(self) -> Self:
        if self.effective_from >= self.effective_to:
            raise ValueError("Effective start must precede end")
        latest = {}
        for entry in sorted(self.intervals, key=lambda item: (item.weekday, item.opens_at)):
            start, end = _minute(entry.opens_at), _minute(entry.closes_at)
            if start >= end or start < latest.get(entry.weekday, 0):
                raise ValueError("Use non-overlapping same-day hours and 24:00 to end at midnight")
            latest[entry.weekday] = end
        return self


@dataclass(frozen=True, order=True)
class Span:
    starts_at: datetime
    ends_at: datetime

    def overlaps(self, other: "Span") -> bool:
        return self.starts_at < other.ends_at and other.starts_at < self.ends_at


@dataclass(frozen=True)
class OperatingCalendar:
    configured: bool
    shifts: list[Span]
    closures: list[Span]

    def available_intervals(self, at: datetime) -> list[Span]:
        intervals = []
        for shift in self.shifts:
            cursor = shift.starts_at
            for closure in self.closures:
                if not shift.overlaps(closure):
                    continue
                if cursor < closure.starts_at and closure.starts_at > at:
                    intervals.append(Span(cursor, closure.starts_at))
                cursor = max(cursor, closure.ends_at)
            if cursor < shift.ends_at and shift.ends_at > at:
                intervals.append(Span(cursor, shift.ends_at))
        return intervals


def _timezone(name: str) -> ZoneInfo:
    try:
        return ZoneInfo(name)
    except (ValueError, ZoneInfoNotFoundError) as error:
        raise CommandProblem(409, "INVALID_STORE_TIMEZONE") from error


def _utc_bound(day: date, minute: int, zone: ZoneInfo) -> datetime | None:
    local = datetime.combine(day, time()) + timedelta(minutes=minute)
    candidate = local.replace(tzinfo=zone, fold=0).astimezone(UTC)
    return candidate if candidate.astimezone(zone).replace(tzinfo=None) == local else None


async def operating_calendar(
    db: AsyncSession,
    store_id: UUID,
    timezone: str,
    at: datetime,
    until: datetime,
) -> OperatingCalendar:
    zone = _timezone(timezone)
    first = at.astimezone(zone).date()
    last = until.astimezone(zone).date()
    headers = list(
        await db.scalars(
            select(StoreSchedule).where(
                StoreSchedule.store_id == store_id,
                StoreSchedule.effective_from <= last,
                StoreSchedule.effective_to > first,
            )
        )
    )
    hours = defaultdict(list)
    for row in await db.scalars(
        select(OperatingHours).where(
            OperatingHours.schedule_id.in_([header.id for header in headers]),
        )
    ):
        hours[row.schedule_id, row.weekday].append(row)
    shifts = []
    for offset in range((last - first).days + 1):
        day = first + timedelta(days=offset)
        header = next((h for h in headers if h.effective_from <= day < h.effective_to), None)
        if header is None:
            continue
        for interval in hours[header.id, day.weekday()]:
            opens = _utc_bound(day, interval.opens_minute, zone)
            closes = _utc_bound(day, interval.closes_minute, zone)
            if opens is not None and closes is not None and opens < until and at < closes:
                shifts.append(Span(opens, closes))
    closures = await db.scalars(
        select(StoreClosure)
        .where(
            StoreClosure.store_id == store_id,
            StoreClosure.cancelled_at.is_(None),
            StoreClosure.starts_at < max((span.ends_at for span in shifts), default=until),
            StoreClosure.ends_at > min((span.starts_at for span in shifts), default=at),
        )
        .order_by(StoreClosure.starts_at, StoreClosure.id)
    )
    return OperatingCalendar(
        bool(headers), sorted(shifts), [Span(row.starts_at, row.ends_at) for row in closures]
    )


async def create_schedule(
    db: AsyncSession,
    store_id: UUID,
    actor: UUID,
    key: UUID,
    body: ScheduleInput,
) -> StoreSchedule:
    store = await lock_operating_store(db, store_id)
    _timezone(store.timezone)
    latest = await db.scalar(
        select(func.max(StoreSchedule.revision)).where(
            StoreSchedule.store_id == store_id,
        )
    )
    revision = next_revision(body.expected_revision, latest)
    conflict = await db.scalar(
        select(StoreSchedule.id)
        .where(
            StoreSchedule.store_id == store_id,
            StoreSchedule.effective_from < body.effective_to,
            StoreSchedule.effective_to > body.effective_from,
        )
        .limit(1)
    )
    if conflict:
        raise CommandProblem(409, "SCHEDULE_PERIOD_OVERLAP")
    schedule = StoreSchedule(
        store_id=store_id,
        actor_id=actor,
        revision=revision,
        reason=body.reason,
        effective_from=body.effective_from,
        effective_to=body.effective_to,
    )
    db.add(schedule)
    await db.flush()
    db.add_all(
        OperatingHours(
            schedule_id=schedule.id,
            weekday=row.weekday,
            opens_minute=_minute(row.opens_at),
            closes_minute=_minute(row.closes_at),
        )
        for row in body.intervals
    )
    record_event(
        db,
        action="platform.schedule.create",
        outcome="SUCCESS",
        target_type="store_schedule",
        target_id=schedule.id,
        actor_user_id=actor,
        store_id=store_id,
        request_id=key,
        facts={"revision": str(revision)},
    )
    await db.flush()
    return schedule


async def create_closure(
    db: AsyncSession,
    store_id: UUID,
    actor: UUID,
    key: UUID,
    body: EffectiveConfig,
) -> StoreClosure:
    next_revision(body.expected_revision, None)
    await lock_operating_store(db, store_id)
    closure = StoreClosure(
        store_id=store_id,
        starts_at=body.starts_at,
        ends_at=body.ends_at,
        actor_id=actor,
        reason=body.reason,
    )
    db.add(closure)
    await db.flush()
    _closure_event(db, closure, actor, key, "create")
    return closure


async def cancel_closure(
    db: AsyncSession,
    store_id: UUID,
    closure_id: UUID,
    actor: UUID,
    key: UUID,
    body: ConfigBody,
) -> StoreClosure:
    await lock_operating_store(db, store_id)
    closure = await db.scalar(
        select(StoreClosure).where(
            StoreClosure.id == closure_id,
            StoreClosure.store_id == store_id,
        )
    )
    if closure is None:
        raise CommandProblem(404, "STORE_CLOSURE_NOT_FOUND")
    revision = next_revision(body.expected_revision, closure.revision)
    if closure.cancelled_at is not None:
        raise CommandProblem(409, "STORE_CLOSURE_ALREADY_CANCELLED")
    closure.revision = revision
    closure.cancelled_at = datetime.now(UTC)
    closure.cancelled_by = actor
    closure.cancellation_reason = body.reason
    _closure_event(db, closure, actor, key, "cancel")
    await db.flush()
    return closure


def _closure_event(db: AsyncSession, closure: StoreClosure, actor: UUID, key: UUID, action: str):
    record_event(
        db,
        action=f"platform.closure.{action}",
        outcome="SUCCESS",
        target_type="store_closure",
        target_id=closure.id,
        actor_user_id=actor,
        store_id=closure.store_id,
        request_id=key,
        facts={"revision": str(closure.revision)},
    )


async def schedule_intervals(
    db: AsyncSession,
    schedule_ids: list[UUID],
) -> dict[UUID, list[IntervalInput]]:
    hours = defaultdict(list)
    rows = await db.scalars(
        select(OperatingHours)
        .where(
            OperatingHours.schedule_id.in_(schedule_ids),
        )
        .order_by(OperatingHours.weekday, OperatingHours.opens_minute)
    )
    for row in rows:
        hours[row.schedule_id].append(
            IntervalInput(
                weekday=row.weekday,
                opens_at=_clock(row.opens_minute),
                closes_at=_clock(row.closes_minute),
            )
        )
    return dict(hours)


def _clock(minutes: int) -> str:
    hour, minute = divmod(minutes, 60)
    return f"{hour:02d}:{minute:02d}"


async def list_schedules(
    db: AsyncSession,
    store_id: UUID,
    after: UUID | None,
    limit: int,
) -> list[StoreSchedule]:
    query = select(StoreSchedule).where(StoreSchedule.store_id == store_id)
    if after:
        query = query.where(StoreSchedule.id > after)
    return list(await db.scalars(query.order_by(StoreSchedule.id).limit(limit)))


async def list_closures(
    db: AsyncSession,
    store_id: UUID,
    after: UUID | None,
    limit: int,
) -> list[StoreClosure]:
    query = select(StoreClosure).where(StoreClosure.store_id == store_id)
    if after:
        query = query.where(StoreClosure.id > after)
    return list(await db.scalars(query.order_by(StoreClosure.id).limit(limit)))
