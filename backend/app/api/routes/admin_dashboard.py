from datetime import UTC, date, datetime, time, timedelta
from typing import Annotated
from uuid import UUID
from zoneinfo import ZoneInfo

from fastapi import APIRouter, Depends, Query
from pydantic import BaseModel
from sqlalchemy import Date, cast, func, select

from app.core.problems import CommandProblem
from app.modules.catalogue.admin_metrics import pending_review_count
from app.modules.catalogue.router import READ_ERRORS, Actor, Db, WorkflowRoute
from app.modules.customer_support.admin_metrics import open_support_count
from app.modules.delivery.admin_metrics import delivery_metrics
from app.modules.delivery.models import DeliveryAttempt, DeliveryTask
from app.modules.fulfilment.admin_metrics import active_pick_count
from app.modules.identity.address_router import private_address_response
from app.modules.identity.authorization import PermissionCode, has_permission
from app.modules.inventory.admin_metrics import inventory_metrics, stock_dashboard_metrics
from app.modules.invoicing.models import CreditNote, Invoice
from app.modules.orders.admin_metrics import order_metrics, scoped_order_ids
from app.modules.orders.models import Order
from app.modules.payments.admin_metrics import pending_refund_count
from app.modules.platform.delivery_availability import store_availability
from app.modules.platform.stores import active_store_timezone, store_timezone

router = APIRouter(
    route_class=WorkflowRoute,
    tags=["admin dashboard"],
    responses=READ_ERRORS,
    dependencies=[Depends(private_address_response)],
)


class DailyPerformance(BaseModel):
    day: date
    orders: int = 0
    delivered: int = 0
    invoiced_paise: int = 0
    credit_paise: int = 0


class RecentOrder(BaseModel):
    id: UUID
    public_ref: str
    channel: str
    status: str
    payable_paise: int
    created_at: datetime


class DashboardView(BaseModel):
    period_start: datetime
    as_of: datetime
    timezone: str
    daily: list[DailyPerformance]
    delivered: int
    invoiced_paise: int
    credit_paise: int
    recent_orders: list[RecentOrder]
    stock_skus: int
    stock_physical_units: int
    stock_available_units: int
    stock_blocked_units: int
    wastage_units: int
    adjustment_units: int
    orders: int
    pending_approvals: int
    inventory_exceptions: int
    near_expiry_lots: int
    picking_tasks: int
    delivery_tasks: int
    payment_exceptions: int
    refunds: int
    support_cases: int
    cash_variances: int
    availability: str


async def performance(db: Db, store_id: UUID, at: datetime, zone: str, days: int):
    tz = ZoneInfo(zone)
    today = at.astimezone(tz).date()
    first = today - timedelta(days=days - 1)
    since = datetime.combine(first, time.min, tzinfo=tz).astimezone(UTC)
    daily = {
        first + timedelta(days=i): DailyPerformance(day=first + timedelta(days=i))
        for i in range(days)
    }

    def day_of(column):
        return cast(func.timezone(zone, column), Date)

    order_day = day_of(Order.created_at)
    orders = await db.execute(
        select(order_day, func.count())
        .where(Order.store_id == store_id, Order.created_at >= since, Order.created_at <= at)
        .group_by(order_day)
    )
    for day, count in orders:
        daily[day].orders = count

    # A completed successful attempt supplies the delivery timestamp. Count each order once.
    completed = (
        select(
            DeliveryTask.order_id.label("order_id"),
            func.min(DeliveryAttempt.completed_at).label("at"),
        )
        .join(DeliveryAttempt, DeliveryAttempt.task_id == DeliveryTask.id)
        .where(DeliveryTask.store_id == store_id, DeliveryAttempt.state == "DELIVERED")
        .group_by(DeliveryTask.order_id)
        .subquery()
    )
    delivery_day = day_of(completed.c.at)
    deliveries = await db.execute(
        select(delivery_day, func.count())
        .where(completed.c.at >= since, completed.c.at <= at)
        .group_by(delivery_day)
    )
    for day, count in deliveries:
        daily[day].delivered = count

    invoice_day = day_of(Invoice.issued_at)
    invoices = await db.execute(
        select(invoice_day, func.sum(Invoice.total_paise))
        .where(Invoice.store_id == store_id, Invoice.issued_at >= since, Invoice.issued_at <= at)
        .group_by(invoice_day)
    )
    for day, amount in invoices:
        daily[day].invoiced_paise = int(amount)

    credit_day = day_of(CreditNote.issued_at)
    credits = await db.execute(
        select(credit_day, func.sum(CreditNote.amount_paise))
        .join(Invoice, Invoice.id == CreditNote.invoice_id)
        .where(
            Invoice.store_id == store_id, CreditNote.issued_at >= since, CreditNote.issued_at <= at
        )
        .group_by(credit_day)
    )
    for day, amount in credits:
        daily[day].credit_paise = int(amount)

    recent = (
        await db.scalars(
            select(Order)
            .where(Order.store_id == store_id, Order.created_at <= at)
            .order_by(Order.created_at.desc(), Order.id.desc())
            .limit(5)
        )
    ).all()
    return (
        since,
        list(daily.values()),
        [
            RecentOrder(
                id=row.id,
                public_ref=row.public_ref,
                channel=row.channel,
                status=row.status,
                payable_paise=row.payable_paise,
                created_at=row.created_at,
            )
            for row in recent
        ],
    )


@router.get("/manager/stores/{store_id}/dashboard")
async def dashboard(
    store_id: UUID, db: Db, actor: Actor, days: Annotated[int, Query(ge=1, le=30)] = 7
) -> DashboardView:
    for permission in (
        PermissionCode.FULFILMENT_MONITOR,
        PermissionCode.PRODUCT_APPROVE,
        PermissionCode.QUARANTINE_DECIDE,
        PermissionCode.DELIVERY_MONITOR,
        PermissionCode.REFUND_DECIDE,
        PermissionCode.SUPPORT_DECIDE,
    ):
        if not await has_permission(db, actor, permission, store_id=store_id):
            raise CommandProblem(403, "STORE_SCOPE_DENIED")
    at = datetime.now(UTC)
    zone = await store_timezone(db, store_id)
    today = at.astimezone(ZoneInfo(zone)).date()
    active = await active_store_timezone(db, store_id)
    availability = (
        (await store_availability(db, store_id, active, at, 1, 1)).service.status
        if active
        else "INACTIVE"
    )
    since, daily, recent = await performance(db, store_id, at, zone, days)
    _, payment_issues = await order_metrics(db, store_id, since)
    exceptions, near_expiry = await inventory_metrics(db, store_id, today)
    deliveries, cash = await delivery_metrics(db, store_id)
    return DashboardView(
        **(await stock_dashboard_metrics(db, store_id, since, at)),
        period_start=since,
        as_of=at,
        timezone=zone,
        daily=daily,
        delivered=sum(row.delivered for row in daily),
        invoiced_paise=sum(row.invoiced_paise for row in daily),
        credit_paise=sum(row.credit_paise for row in daily),
        recent_orders=recent,
        orders=sum(row.orders for row in daily),
        pending_approvals=await pending_review_count(db, store_id),
        inventory_exceptions=exceptions,
        near_expiry_lots=near_expiry,
        picking_tasks=await active_pick_count(db, store_id),
        delivery_tasks=deliveries,
        payment_exceptions=payment_issues,
        refunds=await pending_refund_count(db, scoped_order_ids(store_id)),
        support_cases=await open_support_count(db, store_id),
        cash_variances=cash,
        availability=availability,
    )
