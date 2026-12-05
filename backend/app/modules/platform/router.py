from datetime import UTC, datetime
from typing import Annotated
from uuid import UUID

from fastapi import APIRouter, Depends, Query
from pydantic import BaseModel
from sqlalchemy.ext.asyncio import AsyncSession

from app.db.session import get_db_session
from app.modules.platform.delivery_availability import (
    OperationalAvailability,
    select_delivery_store,
)
from app.modules.platform.serviceability import POSTAL_CODE_PATTERN, resolve_service_area

router = APIRouter(tags=["platform"])


class ServiceabilityResponse(BaseModel):
    serviceable: bool
    store_id: UUID | None = None
    service_area_id: UUID | None = None


@router.get("/serviceability", summary="Check delivery-area coverage by postal code")
async def check_serviceability(
    postal_code: Annotated[
        str, Query(pattern=POSTAL_CODE_PATTERN, description="Six-digit Indian postal code")
    ],
    session: Annotated[AsyncSession, Depends(get_db_session)],
    operational: Annotated[
        bool, Query(description="Include operating and capacity availability")
    ] = False,
) -> ServiceabilityResponse | OperationalAvailability:
    if operational:
        return (await select_delivery_store(session, postal_code, datetime.now(UTC))).service
    serving_area = await resolve_service_area(session, postal_code)
    if serving_area is None:
        return ServiceabilityResponse(serviceable=False)

    return ServiceabilityResponse(
        serviceable=True,
        store_id=serving_area.store_id,
        service_area_id=serving_area.service_area_id,
    )
