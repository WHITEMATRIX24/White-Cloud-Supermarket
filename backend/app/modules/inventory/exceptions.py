from datetime import UTC, datetime
from uuid import UUID

from sqlalchemy import case, select
from sqlalchemy.dialects.postgresql import insert
from sqlalchemy.ext.asyncio import AsyncSession

from app.modules.audit.service import record_event
from app.modules.inventory.integrity_models import InventoryException
from app.modules.inventory.models import AssemblyBatch, AssemblyInput, Lot


async def report_issue(
    db: AsyncSession,
    store_id: UUID,
    code: str,
    request_id: UUID,
    details: dict,
    *,
    lot_id: UUID | None = None,
    sku_id: UUID | None = None,
    scope: str = "reconcile",
) -> None:
    statement = insert(InventoryException).values(
        store_id=store_id,
        lot_id=lot_id,
        sku_id=sku_id,
        code=code,
        issue_key=f"{scope}:{code}:{lot_id or sku_id or store_id}",
        details=details,
        request_id=request_id,
    )
    now = datetime.now(UTC)
    await db.execute(
        statement.on_conflict_do_update(
            constraint="uq_inventory_exception_issue",
            set_={
                "details": details,
                "last_seen_at": now,
                "request_id": request_id,
                "resolved_at": None,
                "acknowledged_at": case(
                    (InventoryException.resolved_at.is_(None), InventoryException.acknowledged_at)
                ),
                "acknowledged_by": case(
                    (InventoryException.resolved_at.is_(None), InventoryException.acknowledged_by)
                ),
                "acknowledgement": case(
                    (InventoryException.resolved_at.is_(None), InventoryException.acknowledgement)
                ),
            },
        )
    )


async def record_safety_hold(
    db: AsyncSession,
    lot: Lot,
    cause: str,
    request_id: UUID,
    *,
    actor_id: UUID | None = None,
    detail: dict | None = None,
) -> None:
    await hold_outputs(db, lot, cause, request_id, actor_id)
    if not lot.safety_hold:
        lot.safety_hold = True
        record_event(
            db,
            action="inventory.safety_hold",
            outcome="SUCCESS",
            target_type="lot",
            target_id=lot.id,
            actor_user_id=actor_id,
            store_id=lot.store_id,
            request_id=request_id,
            facts={"cause": cause},
        )
    scope = f"safety-{cause}"
    # A later expiry must never overwrite a recall or damage hold on the same pack.
    if cause == "ASSEMBLY_SOURCE" and detail:
        scope = f"safety-input-{detail.get('source_cause')}-{detail.get('source_lot_id')}"
    await report_issue(
        db,
        lot.store_id,
        "SAFETY_HOLD_RECONCILIATION_REQUIRED",
        request_id,
        {"cause": cause, "reserved": lot.reserved, "picked": lot.picked_for_orders}
        | (detail or {}),
        lot_id=lot.id,
        sku_id=lot.sku_id,
        scope=scope,
    )


async def hold_outputs(db, source, cause, request_id, actor_id=None):
    if source.assembly_id is not None:
        return
    outputs = await db.scalars(
        select(Lot)
        .join(AssemblyBatch, AssemblyBatch.id == Lot.assembly_id)
        .join(AssemblyInput, AssemblyInput.assembly_id == AssemblyBatch.id)
        .where(
            AssemblyInput.lot_id == source.id,
            Lot.store_id == source.store_id,
            AssemblyBatch.reversed_at.is_(None),
        )
        .order_by(Lot.id)
        .with_for_update(of=Lot)
        .execution_options(populate_existing=True)
    )
    for output in outputs:
        await record_safety_hold(
            db,
            output,
            "ASSEMBLY_SOURCE",
            request_id,
            actor_id=actor_id,
            detail={"source_lot_id": str(source.id), "source_cause": cause},
        )
