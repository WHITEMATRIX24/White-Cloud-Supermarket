from datetime import date, timedelta
from uuid import UUID

from sqlalchemy import func, select
from sqlalchemy.ext.asyncio import AsyncSession

from app.modules.inventory.integrity_models import InventoryException, ReconciliationRun
from app.modules.inventory.models import Lot, StoreInventory


async def inventory_metrics(db: AsyncSession, store: UUID, today: date) -> tuple[int, int]:
    exceptions = await db.scalar(
        select(func.count())
        .select_from(InventoryException)
        .where(
            InventoryException.store_id == store,
            InventoryException.resolved_at.is_(None),
        )
    )
    expiry = await db.scalar(
        select(func.count())
        .select_from(Lot)
        .where(
            Lot.store_id == store,
            Lot.physical_on_hand > 0,
            Lot.expires_on >= today,
            Lot.expires_on <= today + timedelta(days=7),
        )
    )
    return exceptions or 0, expiry or 0


async def inventory_report(db, store, kind, since, until, limit):
    if kind == "inventory":
        model, date_field = StoreInventory, StoreInventory.sku_id
        query = select(
            model.sku_id,
            model.physical_on_hand,
            model.sellable_on_hand,
            model.reserved,
            model.picked_for_orders,
            model.blocked_on_hand,
        )
        headings = ("SKU", "Physical", "Sellable", "Reserved", "Picked", "Blocked")
    elif kind == "expiry":
        model, date_field = Lot, Lot.expires_on
        query = (
            select(
                model.batch_no, model.sku_id, model.expires_on, model.physical_on_hand, model.status
            )
            .where(
                model.physical_on_hand > 0,
                date_field >= since.date(),
                date_field < until.date(),
            )
            .order_by(date_field, model.id)
        )
        headings = ("Batch", "SKU", "Expiry date", "Physical units", "Status")
    elif kind == "reconciliation":
        model, date_field = ReconciliationRun, ReconciliationRun.created_at
        query = select(model.id, model.issue_count, model.created_at, model.actor_id)
        headings = ("Run", "Findings", "Created", "Actor")
    else:
        model, date_field = InventoryException, InventoryException.opened_at
        query = select(
            model.code, model.lot_id, model.opened_at, model.acknowledged_at, model.resolved_at
        )
        headings = ("Exception", "Lot", "Opened", "Acknowledged", "Resolved")
    if kind not in {"inventory", "expiry"}:
        query = query.where(date_field >= since, date_field < until).order_by(
            date_field.desc(), model.id
        )
    if kind == "inventory":
        query = query.order_by(date_field)
    rows = await db.execute(query.where(model.store_id == store).limit(limit))
    return headings, rows.all()
