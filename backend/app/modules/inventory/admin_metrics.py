from datetime import date, timedelta
from uuid import UUID

from sqlalchemy import func, or_, select
from sqlalchemy.ext.asyncio import AsyncSession

from app.modules.catalogue.models import Sku
from app.modules.inventory.integrity_models import InventoryException, ReconciliationRun
from app.modules.inventory.models import Lot, StockMovement, StoreInventory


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
        query = query.where(
            or_(
                model.physical_on_hand > 0,
                select(Sku.id).where(Sku.id == model.sku_id, Sku.is_active).exists(),
            )
        ).order_by(date_field)
    rows = await db.execute(query.where(model.store_id == store).limit(limit))
    return headings, rows.all()


async def stock_dashboard_metrics(db, store, since, at):
    balances = (
        await db.execute(
            select(
                func.count(),
                func.coalesce(func.sum(StoreInventory.physical_on_hand), 0),
                func.coalesce(
                    func.sum(StoreInventory.sellable_on_hand - StoreInventory.reserved), 0
                ),
                func.coalesce(func.sum(StoreInventory.blocked_on_hand), 0),
            ).where(StoreInventory.store_id == store, StoreInventory.physical_on_hand > 0)
        )
    ).one()
    moves = (
        await db.execute(
            select(StockMovement.kind, func.sum(-StockMovement.physical_delta))
            .join(Lot, Lot.id == StockMovement.lot_id)
            .where(
                Lot.store_id == store,
                StockMovement.occurred_at >= since,
                StockMovement.occurred_at <= at,
                StockMovement.kind.in_(("WASTAGE", "ADJUSTMENT")),
                StockMovement.physical_delta < 0,
            )
            .group_by(StockMovement.kind)
        )
    ).all()
    removed = {kind: int(quantity) for kind, quantity in moves}
    return {
        "stock_skus": balances[0],
        "stock_physical_units": int(balances[1]),
        "stock_available_units": int(balances[2]),
        "stock_blocked_units": int(balances[3]),
        "wastage_units": removed.get("WASTAGE", 0),
        "adjustment_units": removed.get("ADJUSTMENT", 0),
    }


async def wastage_report(db, store, since, until, limit):
    from app.modules.catalogue.models import ProductVersion

    records = await db.execute(
        select(
            ProductVersion.name,
            Lot.batch_no,
            StockMovement.kind,
            StockMovement.reason,
            -StockMovement.physical_delta,
            StockMovement.occurred_at,
        )
        .join(Lot, Lot.id == StockMovement.lot_id)
        .join(ProductVersion, ProductVersion.id == Lot.product_version_id)
        .where(
            Lot.store_id == store,
            StockMovement.occurred_at >= since,
            StockMovement.occurred_at < until,
            StockMovement.kind.in_(("WASTAGE", "ADJUSTMENT")),
            StockMovement.physical_delta < 0,
        )
        .order_by(StockMovement.occurred_at.desc(), StockMovement.id)
        .limit(limit)
    )
    return (
        "Product",
        "Batch",
        "Movement type",
        "Reason",
        "Units removed",
        "Recorded at",
    ), records.all()
