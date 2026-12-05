from typing import Annotated

from fastapi import APIRouter, Depends, HTTPException, status
from pydantic import BaseModel
from sqlalchemy.ext.asyncio import AsyncSession

from app.db.session import get_db_session
from app.modules.identity.authorization import ActorContext
from app.modules.identity.router import get_staff_actor
from app.modules.inventory.receiving import (
    InvalidReceipt,
    PostedReceipt,
    ReceiptConflict,
    ReceiptSubmission,
    post_receipt,
)

router = APIRouter(prefix="/staff", tags=["stock receiving"])


class ReceiptProblem(BaseModel):
    detail: str


class ReceiptValidationProblem(BaseModel):
    detail: str | list[dict[str, object]]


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
