from dataclasses import dataclass
from datetime import datetime
from typing import Literal
from uuid import UUID

from pydantic import BaseModel, ConfigDict
from sqlalchemy.ext.asyncio import AsyncSession

from app.core.problems import CommandProblem
from app.modules.delivery_capacity.service import HORIZON, Candidate, capacity_availability
from app.modules.delivery_pricing.service import resolve_fee
from app.modules.platform.serviceability import has_active_area, serving_areas
from app.modules.platform.stores import active_store_timezone

AvailabilityStatus = Literal[
    "SERVICEABLE",
    "UNSUPPORTED_POSTCODE",
    "STORE_CLOSED",
    "TEMPORARILY_UNAVAILABLE",
    "NO_CAPACITY",
]


class OperatingWindow(BaseModel):
    model_config = ConfigDict(from_attributes=True)
    starts_at: datetime
    ends_at: datetime


class DeliveryWindow(OperatingWindow):
    window_id: UUID | None
    policy_id: UUID
    policy_revision: int
    workload_starts_at: datetime


class OperationalAvailability(BaseModel):
    serviceable: bool
    store_id: UUID | None = None
    service_area_id: UUID | None = None
    status: AvailabilityStatus
    reason: str | None = None
    is_open: bool = False
    next_operating_window: OperatingWindow | None = None
    has_delivery_capacity: bool = False


class FeeEstimate(BaseModel):
    model_config = ConfigDict(from_attributes=True)
    rule_id: UUID
    revision: int
    fee_paise: int
    currency: Literal["INR"]
    tax_profile_id: UUID
    tax_classification_id: UUID
    tax_rate_basis_points: int
    tax_inclusive: bool


class DeliveryEstimate(OperationalAvailability):
    advisory: Literal[True] = True
    delivery_window: DeliveryWindow | None = None
    fee: FeeEstimate | None = None
    pricing_unavailability: str | None = None


@dataclass(frozen=True)
class StoreAvailability:
    service: OperationalAvailability
    candidate: Candidate | None = None


async def store_availability(
    db: AsyncSession,
    store_id: UUID,
    timezone: str,
    at: datetime,
    orders: int,
    units: int,
    area_id: UUID | None = None,
) -> StoreAvailability:
    view = OperationalAvailability(
        serviceable=True,
        store_id=store_id,
        service_area_id=area_id,
        status="TEMPORARILY_UNAVAILABLE",
    )
    try:
        availability = await capacity_availability(db, store_id, timezone, at, at + HORIZON)
    except CommandProblem as error:
        if error.code != "INVALID_STORE_TIMEZONE":
            raise
        view.reason = "OPERATING_HOURS_UNAVAILABLE"
        return StoreAvailability(view)
    calendar = availability.calendar
    open_intervals = calendar.available_intervals(at)
    if open_intervals:
        first = open_intervals[0]
        view.is_open = first.starts_at <= at < first.ends_at
        view.next_operating_window = OperatingWindow.model_validate(first)
    suspended = any(closure.starts_at <= at < closure.ends_at for closure in calendar.closures)
    candidate = next((row for row in availability.windows if row.fits(orders, units)), None)
    view.has_delivery_capacity = candidate is not None
    if suspended:
        view.reason = "STORE_SUSPENDED"
    elif not calendar.configured:
        view.reason = "OPERATING_HOURS_UNCONFIGURED"
    elif not view.is_open:
        view.status = "STORE_CLOSED"
        view.reason = "STORE_CLOSED"
    elif candidate:
        view.status = "SERVICEABLE"
    elif not availability.has_policy:
        view.reason = "CAPACITY_POLICY_UNCONFIGURED"
    else:
        view.status = "NO_CAPACITY"
        view.reason = "NO_DELIVERY_CAPACITY"
    return StoreAvailability(view, candidate)


async def select_delivery_store(
    db: AsyncSession,
    postal_code: str,
    at: datetime,
    orders: int = 1,
    units: int = 1,
) -> StoreAvailability:
    stores = await serving_areas(db, postal_code)
    fallback = None
    checked: set[UUID] = set()
    for store in stores:
        if store.store_id in checked:
            continue
        checked.add(store.store_id)
        result = await store_availability(
            db,
            store.store_id,
            store.timezone,
            at,
            orders,
            units,
            store.service_area_id,
        )
        if result.candidate:
            return result
        if fallback is None:
            fallback = result
    if fallback:
        return fallback
    covered = await has_active_area(db, postal_code)
    return StoreAvailability(
        OperationalAvailability(
            serviceable=False,
            status="TEMPORARILY_UNAVAILABLE" if covered else "UNSUPPORTED_POSTCODE",
            reason="STORE_UNAVAILABLE" if covered else "UNSUPPORTED_POSTCODE",
        )
    )


def render_window(candidate: Candidate, at: datetime) -> DeliveryWindow:
    return DeliveryWindow(
        starts_at=candidate.span.starts_at,
        ends_at=candidate.span.ends_at,
        window_id=candidate.persisted.id if candidate.persisted else None,
        policy_id=candidate.policy.id,
        policy_revision=candidate.policy.revision,
        workload_starts_at=max(candidate.span.starts_at, at),
    )


async def delivery_estimate(
    db: AsyncSession,
    postal_code: str,
    at: datetime,
    orders: int,
    units: int,
) -> DeliveryEstimate:
    selected = await select_delivery_store(db, postal_code, at, orders, units)
    view = DeliveryEstimate.model_validate(selected.service.model_dump())
    if selected.candidate:
        view.delivery_window = render_window(selected.candidate, at)
    if view.store_id and view.service_area_id:
        fee, unavailability = await resolve_fee(db, view.store_id, view.service_area_id, at)
        view.fee = FeeEstimate.model_validate(fee) if fee else None
        view.pricing_unavailability = unavailability
    return view


async def manager_availability(db: AsyncSession, store_id: UUID, at: datetime) -> DeliveryEstimate:
    timezone = await active_store_timezone(db, store_id)
    if timezone is None:
        return DeliveryEstimate(
            serviceable=False,
            store_id=store_id,
            status="TEMPORARILY_UNAVAILABLE",
            reason="STORE_UNAVAILABLE",
        )
    selected = await store_availability(db, store_id, timezone, at, 1, 1)
    result = DeliveryEstimate.model_validate(selected.service.model_dump())
    if selected.candidate:
        result.delivery_window = render_window(selected.candidate, at)
    return result
