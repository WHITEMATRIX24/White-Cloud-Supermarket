from datetime import UTC, date, datetime
from uuid import UUID
from zoneinfo import ZoneInfo

from pydantic import BaseModel
from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession

from app.modules.delivery.admin_metrics import delivery_metrics, unsettled_cash
from app.modules.delivery_capacity.service import lifecycle_capacity
from app.modules.delivery_pricing.service import areas_with_valid_fees
from app.modules.fulfilment.admin_metrics import active_pick_count
from app.modules.inventory.admin_metrics import inventory_metrics
from app.modules.orders.admin_metrics import outstanding_orders, scoped_order_ids
from app.modules.payments.admin_metrics import pending_refund_count
from app.modules.platform.models import (
    LegalEntity,
    ServiceArea,
    ServiceAreaPostalCode,
    Store,
    StoreServiceArea,
)
from app.modules.platform.operating_models import OperatingHours, StoreSchedule


class StoreReadiness(BaseModel):
    active: bool
    activation_missing: list[str]
    deactivation_blockers: dict[str, int]


async def activation_gaps(db: AsyncSession, store: Store) -> list[str]:
    now = datetime.now(UTC)
    local_day = now.astimezone(ZoneInfo(store.timezone)).date()
    coverage = (
        select(StoreServiceArea.service_area_id)
        .join(ServiceArea, ServiceArea.id == StoreServiceArea.service_area_id)
        .join(ServiceAreaPostalCode, ServiceAreaPostalCode.service_area_id == ServiceArea.id)
        .where(
            StoreServiceArea.store_id == store.id, StoreServiceArea.is_active, ServiceArea.is_active
        )
    )
    tests = {
        "LEGAL_ENTITY_INACTIVE": select(LegalEntity.id).where(
            LegalEntity.id == store.legal_entity_id, LegalEntity.is_active
        ),
        "OPERATING_HOURS_MISSING": select(StoreSchedule.id)
        .join(OperatingHours, OperatingHours.schedule_id == StoreSchedule.id)
        .where(StoreSchedule.store_id == store.id, StoreSchedule.effective_to > local_day),
    }
    missing = [code for code, query in tests.items() if await db.scalar(query.limit(1)) is None]
    served = set(await db.scalars(coverage.distinct()))
    if not served:
        missing.append("POSTCODE_COVERAGE_MISSING")
    elif served - await areas_with_valid_fees(db, store.id, now):
        missing.append("DELIVERY_FEE_MISSING")
    enabled, _ = await lifecycle_capacity(db, store.id, now)
    if not enabled:
        missing.append("CAPACITY_POLICY_MISSING")
    return missing


async def deactivation_blockers(db: AsyncSession, store: UUID) -> dict[str, int]:
    orders = await outstanding_orders(db, store)
    delivery, variance = await delivery_metrics(db, store)
    stock_issues, _ = await inventory_metrics(db, store, date.today())
    _, held = await lifecycle_capacity(db, store, datetime.now(UTC))
    indicators = {
        **orders,
        "ACTIVE_PICK_TASKS": await active_pick_count(db, store),
        "ACTIVE_DELIVERY_TASKS": delivery,
        "UNRESOLVED_SETTLEMENTS": variance,
        "UNSETTLED_CASH": await unsettled_cash(db, store),
        "UNCLEARED_INVENTORY_EXCEPTIONS": stock_issues,
        "ACTIVE_CAPACITY_ALLOCATIONS": held,
        "UNRESOLVED_ONLINE_REFUNDS": await pending_refund_count(db, scoped_order_ids(store)),
    }
    return {key: value for key, value in indicators.items() if value}
