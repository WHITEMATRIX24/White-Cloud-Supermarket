from bisect import bisect_left
from dataclasses import dataclass
from datetime import UTC, datetime, timedelta
from typing import Literal
from uuid import UUID

from pydantic import Field
from sqlalchemy import func, select
from sqlalchemy.ext.asyncio import AsyncSession

from app.core.effective import EffectiveConfig, next_revision
from app.core.problems import CommandProblem
from app.modules.audit.service import record_event
from app.modules.delivery_capacity.models import CapacityAllocation, CapacityPolicy, CapacityWindow
from app.modules.platform.operating import OperatingCalendar, Span, operating_calendar
from app.modules.platform.stores import active_store_timezone, lock_operating_store

HORIZON = timedelta(days=7)


async def lifecycle_capacity(db: AsyncSession, store: UUID, now: datetime) -> tuple[bool, int]:
    policy = await db.scalar(
        select(CapacityPolicy.id)
        .where(
            CapacityPolicy.store_id == store,
            CapacityPolicy.status == "ACTIVE",
            CapacityPolicy.ends_at > now,
        )
        .limit(1)
    )
    held = await db.scalar(
        select(func.count())
        .select_from(CapacityAllocation)
        .where(
            CapacityAllocation.store_id == store,
            CapacityAllocation.state.in_(("HELD", "COMMITTED")),
        )
    )
    return policy is not None, held or 0


class CapacityInput(EffectiveConfig):
    window_minutes: int = Field(default=30, strict=True, ge=5, le=240)
    max_orders: int = Field(strict=True, gt=0, le=1_000_000)
    max_item_units: int = Field(strict=True, gt=0, le=1_000_000_000)
    status: Literal["ACTIVE", "DISABLED"] = "ACTIVE"


@dataclass(frozen=True)
class Candidate:
    span: Span
    policy: CapacityPolicy
    persisted: CapacityWindow | None

    @property
    def remaining_orders(self) -> int:
        row = self.persisted
        if row is None:
            return self.policy.max_orders
        return row.max_orders - row.held_orders - row.committed_orders - row.consumed_orders

    @property
    def remaining_item_units(self) -> int:
        row = self.persisted
        if row is None:
            return self.policy.max_item_units
        return (
            row.max_item_units
            - row.held_item_units
            - row.committed_item_units
            - row.consumed_item_units
        )

    def fits(self, orders: int, units: int) -> bool:
        return (
            (self.persisted is None or self.persisted.status == "OPEN")
            and self.remaining_orders >= orders
            and self.remaining_item_units >= units
        )


@dataclass(frozen=True)
class CapacityAvailability:
    calendar: OperatingCalendar
    has_policy: bool
    windows: list[Candidate]


async def _latest_revision(db: AsyncSession, store_id: UUID) -> int | None:
    return await db.scalar(
        select(func.max(CapacityPolicy.revision)).where(
            CapacityPolicy.store_id == store_id,
        )
    )


async def create_policy(
    db: AsyncSession,
    store_id: UUID,
    actor: UUID,
    key: UUID,
    body: CapacityInput,
) -> CapacityPolicy:
    await lock_operating_store(db, store_id)
    revision = next_revision(body.expected_revision, await _latest_revision(db, store_id))
    overlap = await db.scalar(
        select(CapacityPolicy.id)
        .where(
            CapacityPolicy.store_id == store_id,
            CapacityPolicy.starts_at < body.ends_at,
            CapacityPolicy.ends_at > body.starts_at,
        )
        .limit(1)
    )
    if overlap:
        raise CommandProblem(409, "CAPACITY_POLICY_PERIOD_OVERLAP")
    policy = CapacityPolicy(
        store_id=store_id,
        revision=revision,
        actor_id=actor,
        **body.model_dump(exclude={"expected_revision"}),
    )
    db.add(policy)
    await db.flush()
    record_event(
        db,
        action="delivery_capacity.policy.create",
        outcome="SUCCESS",
        target_type="capacity_policy",
        target_id=policy.id,
        actor_user_id=actor,
        store_id=store_id,
        request_id=key,
        facts={"revision": str(revision)},
    )
    return policy


def _candidate_spans(
    calendar: OperatingCalendar,
    policies: list[CapacityPolicy],
    start: datetime,
    end: datetime,
):
    for shift in calendar.shifts:
        for policy in policies:
            duration = timedelta(minutes=policy.window_minutes)
            anchor = max(shift.starts_at, policy.starts_at)
            closes = min(shift.ends_at, policy.ends_at)
            cursor = anchor + duration * max(0, (start - anchor) // duration)
            while cursor < end and cursor + duration <= closes:
                span = Span(cursor, cursor + duration)
                if span.ends_at > start and not any(
                    span.overlaps(closure) for closure in calendar.closures
                ):
                    yield span, policy
                cursor += duration


async def capacity_availability(
    db: AsyncSession,
    store_id: UUID,
    timezone: str,
    start: datetime,
    end: datetime,
) -> CapacityAvailability:
    calendar = await operating_calendar(db, store_id, timezone, start, end)
    policies = list(
        await db.scalars(
            select(CapacityPolicy)
            .where(
                CapacityPolicy.store_id == store_id,
                CapacityPolicy.status == "ACTIVE",
                CapacityPolicy.starts_at < end,
                CapacityPolicy.ends_at > start,
            )
            .order_by(CapacityPolicy.starts_at)
        )
    )
    # Include a complete window that intersects either boundary of the requested horizon.
    existing = list(
        await db.scalars(
            select(CapacityWindow)
            .where(
                CapacityWindow.store_id == store_id,
                CapacityWindow.starts_at < end + timedelta(hours=4),
                CapacityWindow.ends_at > start - timedelta(hours=4),
            )
            .order_by(CapacityWindow.starts_at)
        )
    )
    starts = [row.starts_at for row in existing]
    windows = []
    for span, policy in sorted(
        _candidate_spans(calendar, policies, start, end), key=lambda pair: pair[0]
    ):
        previous_index = bisect_left(starts, span.ends_at) - 1
        previous = existing[previous_index] if previous_index >= 0 else None
        if previous and previous.ends_at > span.starts_at:
            if (previous.starts_at, previous.ends_at, previous.policy_id) != (
                span.starts_at,
                span.ends_at,
                policy.id,
            ):
                # Keep existing workload on its original window after a configuration change.
                continue
            windows.append(Candidate(span, policy, previous))
        else:
            windows.append(Candidate(span, policy, None))
    return CapacityAvailability(calendar, bool(policies), windows)


async def generate_windows(
    db: AsyncSession,
    store_id: UUID,
    actor: UUID,
    key: UUID,
    body: EffectiveConfig,
    *,
    now: datetime | None = None,
) -> list[CapacityWindow]:
    now = now or datetime.now(UTC)
    if body.ends_at > now + HORIZON or body.ends_at <= now:
        raise CommandProblem(422, "CAPACITY_GENERATION_HORIZON")
    await lock_operating_store(db, store_id)
    timezone = await active_store_timezone(db, store_id)
    if not timezone:
        raise CommandProblem(409, "STORE_UNAVAILABLE")
    next_revision(body.expected_revision, await _latest_revision(db, store_id))
    availability = await capacity_availability(
        db, store_id, timezone, max(now, body.starts_at), body.ends_at
    )
    rows = []
    created = 0
    for candidate in availability.windows:
        row = candidate.persisted
        if row is None:
            row = create_window(db, store_id, candidate)
            created += 1
        rows.append(row)
    record_event(
        db,
        action="delivery_capacity.windows.generate",
        outcome="SUCCESS",
        target_type="store",
        target_id=store_id,
        actor_user_id=actor,
        store_id=store_id,
        request_id=key,
        facts={"created_count": str(created)},
    )
    await db.flush()
    return rows


def create_window(db: AsyncSession, store_id: UUID, candidate: Candidate) -> CapacityWindow:
    policy = candidate.policy
    row = CapacityWindow(
        store_id=store_id,
        policy_id=policy.id,
        starts_at=candidate.span.starts_at,
        ends_at=candidate.span.ends_at,
        max_orders=policy.max_orders,
        max_item_units=policy.max_item_units,
    )
    db.add(row)
    return row


async def list_policies(
    db: AsyncSession,
    store_id: UUID,
    after: UUID | None,
    limit: int,
) -> list[CapacityPolicy]:
    query = select(CapacityPolicy).where(CapacityPolicy.store_id == store_id)
    if after:
        query = query.where(CapacityPolicy.id > after)
    return list(await db.scalars(query.order_by(CapacityPolicy.id).limit(limit)))


async def current_windows(
    db: AsyncSession,
    store_id: UUID,
    now: datetime,
    after: datetime | None,
    limit: int,
) -> tuple[list[CapacityWindow], set[UUID]]:
    query = select(CapacityWindow).where(
        CapacityWindow.store_id == store_id,
        CapacityWindow.ends_at > now,
    )
    if after:
        query = query.where(CapacityWindow.starts_at > after)
    rows = list(await db.scalars(query.order_by(CapacityWindow.starts_at).limit(limit)))
    timezone = await active_store_timezone(db, store_id)
    if not rows or timezone is None:
        return rows, set()
    start = max(now, rows[0].starts_at)
    end = min(rows[-1].ends_at, now + HORIZON + timedelta(hours=4))
    if start >= end:
        return rows, set()
    availability = await capacity_availability(db, store_id, timezone, start, end)
    return rows, {
        window.persisted.id
        for window in availability.windows
        if window.persisted and window.persisted.status == "OPEN"
    }
