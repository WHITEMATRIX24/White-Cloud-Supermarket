from datetime import datetime
from typing import Annotated, Literal
from uuid import UUID

from fastapi import APIRouter, Depends, HTTPException, Query, Response, status
from pydantic import BaseModel
from sqlalchemy import func, select
from sqlalchemy.ext.asyncio import AsyncSession

from app.db.session import get_db_session
from app.modules.catalogue.models import Supplier
from app.modules.catalogue.receiving import (
    ReceivingChoice,
    receiving_classifications,
    receiving_suppliers,
    receiving_versions,
)
from app.modules.identity.authorization import ActorContext, PermissionCode, has_permission
from app.modules.identity.router import get_staff_actor
from app.modules.inventory.models import Bin, Lot, StockReceipt
from app.modules.inventory.receiving import (
    InvalidReceipt,
    PostedReceipt,
    ReceiptConflict,
    ReceiptSubmission,
    post_receipt,
)

router = APIRouter(prefix="/staff", tags=["stock receiving"])
Db = Annotated[AsyncSession, Depends(get_db_session)]
Actor = Annotated[ActorContext, Depends(get_staff_actor)]


class ReceiptProblem(BaseModel):
    detail: str


class ReceiptValidationProblem(BaseModel):
    detail: str | list[dict[str, object]]


class ReceiptHistoryItem(BaseModel):
    id: UUID
    received_at: datetime
    invoice_ref: str | None
    lot_count: int
    blocked_units: int
    supplier_name: str | None = None


async def _require_receiver(db: Db, actor: Actor, store_id: UUID) -> None:
    if not await has_permission(db, actor, PermissionCode.RECEIPT_SUBMIT, store_id=store_id):
        raise HTTPException(status_code=403, detail="Receiving store scope required")


@router.get("/stores/{store_id}/receiving/options/{kind}")
async def receiving_options(
    store_id: UUID,
    kind: Literal["suppliers", "bins", "versions", "categories", "tax"],
    response: Response,
    db: Db,
    actor: Actor,
    q: Annotated[str, Query(max_length=100)] = "",
    limit: Annotated[int, Query(ge=1, le=50)] = 25,
) -> list[ReceivingChoice]:
    await _require_receiver(db, actor, store_id)
    response.headers["Cache-Control"] = "no-store"
    search = q.strip()
    if kind == "suppliers":
        return await receiving_suppliers(db, search, limit)
    if kind == "versions":
        return await receiving_versions(db, store_id, search, limit)
    if kind in {"categories", "tax"}:
        return await receiving_classifications(db, tax=kind == "tax", search=search, limit=limit)
    query = select(Bin.id, Bin.code).where(Bin.store_id == store_id, Bin.is_active)
    if search:
        query = query.where(Bin.code.icontains(search, autoescape=True))
    return [
        ReceivingChoice(id=bin_id, label=code, detail="")
        for bin_id, code in await db.execute(query.order_by(Bin.code, Bin.id).limit(limit))
    ]


@router.get("/stores/{store_id}/receiving/receipts")
async def receipt_history(
    store_id: UUID,
    response: Response,
    db: Db,
    actor: Actor,
    limit: Annotated[int, Query(ge=1, le=50)] = 25,
) -> list[ReceiptHistoryItem]:
    await _require_receiver(db, actor, store_id)
    response.headers["Cache-Control"] = "no-store"
    recent = (
        select(
            StockReceipt.id,
            StockReceipt.received_at,
            StockReceipt.supplier_invoice_ref,
            Supplier.name.label("supplier_name"),
        )
        .join(Supplier, Supplier.id == StockReceipt.supplier_id)
        .where(StockReceipt.store_id == store_id)
        .order_by(StockReceipt.received_at.desc(), StockReceipt.id.desc())
        .limit(limit)
        .subquery()
    )
    rows = await db.execute(
        select(recent, func.count(Lot.id), func.coalesce(func.sum(Lot.blocked_on_hand), 0))
        .outerjoin(Lot, Lot.stock_receipt_id == recent.c.id)
        .group_by(
            recent.c.id, recent.c.received_at, recent.c.supplier_invoice_ref, recent.c.supplier_name
        )
        .order_by(recent.c.received_at.desc(), recent.c.id.desc())
    )
    return [
        ReceiptHistoryItem(
            id=receipt,
            received_at=received_at,
            invoice_ref=invoice,
            lot_count=lots,
            blocked_units=blocked,
            supplier_name=supplier_name,
        )
        for receipt, received_at, invoice, supplier_name, lots, blocked in rows
    ]


@router.post(
    "/receipts",
    status_code=status.HTTP_201_CREATED,
    responses={
        401: {"model": ReceiptProblem, "description": "Staff authentication required"},
        403: {"model": ReceiptProblem, "description": "Receiver role or store scope required"},
        409: {"model": ReceiptProblem, "description": "Client event ID has a conflicting payload"},
        422: {
            "model": ReceiptValidationProblem,
            "description": "Invalid receipt or source records",
        },
    },
)
async def submit_receipt(
    receipt: ReceiptSubmission,
    db: Annotated[AsyncSession, Depends(get_db_session)],
    actor: Annotated[ActorContext, Depends(get_staff_actor)],
) -> PostedReceipt:
    try:
        result = await post_receipt(db, actor, receipt)
    except PermissionError as error:
        raise HTTPException(status_code=403, detail=str(error)) from error
    except ReceiptConflict as error:
        raise HTTPException(status_code=409, detail=str(error)) from error
    except InvalidReceipt as error:
        raise HTTPException(status_code=422, detail=str(error)) from error
    await db.commit()
    return result
