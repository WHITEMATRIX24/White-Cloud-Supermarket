from datetime import UTC, datetime, timedelta
from typing import Annotated
from uuid import UUID
from zoneinfo import ZoneInfo

from fastapi import APIRouter, Depends, Query
from pydantic import BaseModel

from app.core.problems import CommandProblem
from app.modules.catalogue.admin_metrics import pending_review_count
from app.modules.catalogue.router import READ_ERRORS, Actor, Db, WorkflowRoute
from app.modules.customer_support.admin_metrics import open_support_count
from app.modules.delivery.admin_metrics import delivery_metrics
from app.modules.fulfilment.admin_metrics import active_pick_count
from app.modules.identity.address_router import private_address_response
from app.modules.identity.authorization import PermissionCode, has_permission
from app.modules.inventory.admin_metrics import inventory_metrics
from app.modules.orders.admin_metrics import order_metrics, scoped_order_ids
from app.modules.payments.admin_metrics import pending_refund_count
from app.modules.platform.delivery_availability import store_availability
from app.modules.platform.stores import active_store_timezone, store_timezone

router = APIRouter(
    route_class=WorkflowRoute,
    tags=["admin dashboard"],
    responses=READ_ERRORS,
    dependencies=[Depends(private_address_response)],
)


class DashboardView(BaseModel):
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
    orders, payment_issues = await order_metrics(db, store_id, at - timedelta(days=days))
    exceptions, near_expiry = await inventory_metrics(db, store_id, today)
    deliveries, cash = await delivery_metrics(db, store_id)
    return DashboardView(
        orders=orders,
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
