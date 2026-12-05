from datetime import UTC, datetime
from typing import Annotated, Literal
from uuid import UUID

from fastapi import APIRouter, Depends, Query, Response
from pydantic import BaseModel

from app.core.idempotency import commit_command
from app.modules.catalogue.router import WRITE_ERRORS, Db, RequestId, WorkflowRoute
from app.modules.identity.addresses import (
    AddressCreate,
    AddressResult,
    AddressRevision,
    AddressUpdate,
    AddressView,
    change_address,
    create_address,
    list_addresses,
    owned_address,
)
from app.modules.identity.authorization import ActorContext
from app.modules.identity.customer_router import get_customer_actor
from app.modules.platform.delivery_availability import (
    DeliveryEstimate,
    OperationalAvailability,
    delivery_estimate,
    select_delivery_store,
)

Customer = Annotated[ActorContext, Depends(get_customer_actor)]


def private_address_response(response: Response) -> None:
    response.headers["Cache-Control"] = "private, no-store"


router = APIRouter(
    prefix="/customer/addresses",
    tags=["customer addresses"],
    route_class=WorkflowRoute,
    responses=WRITE_ERRORS,
    dependencies=[Depends(private_address_response)],
)


class AddressPage(BaseModel):
    items: list[AddressView]
    next_after: UUID | None = None


@router.get("")
async def addresses(
    db: Db,
    customer: Customer,
    include_archived: bool = False,
    after: UUID | None = None,
    limit: Annotated[int, Query(ge=1, le=100)] = 25,
) -> AddressPage:
    rows = await list_addresses(
        db,
        customer.user_id,
        include_archived=include_archived,
        after=after,
        limit=limit + 1,
    )
    return AddressPage(
        items=[AddressView.model_validate(row) for row in rows[:limit]],
        next_after=rows[limit - 1].id if len(rows) > limit else None,
    )


@router.post("", status_code=201)
async def create(body: AddressCreate, key: RequestId, db: Db, customer: Customer) -> AddressResult:
    return await commit_command(
        db,
        customer.user_id,
        key,
        "address:create",
        body,
        AddressResult,
        lambda: create_address(db, customer.user_id, key, body),
    )


@router.get("/{address_id}")
async def read(address_id: UUID, db: Db, customer: Customer) -> AddressView:
    return AddressView.model_validate(await owned_address(db, customer.user_id, address_id))


@router.put("/{address_id}")
async def replace(
    address_id: UUID,
    body: AddressUpdate,
    key: RequestId,
    db: Db,
    customer: Customer,
) -> AddressResult:
    return await commit_command(
        db,
        customer.user_id,
        key,
        f"address:{address_id}:update",
        body,
        AddressResult,
        lambda: change_address(db, customer.user_id, address_id, key, "update", body),
    )


async def _change(
    address_id: UUID,
    action: Literal["archive", "default"],
    body: AddressRevision,
    key: RequestId,
    db: Db,
    customer: Customer,
) -> AddressResult:
    return await commit_command(
        db,
        customer.user_id,
        key,
        f"address:{address_id}:{action}",
        body,
        AddressResult,
        lambda: change_address(db, customer.user_id, address_id, key, action, body),
    )


@router.post("/{address_id}/archive")
async def archive(
    address_id: UUID,
    body: AddressRevision,
    key: RequestId,
    db: Db,
    customer: Customer,
) -> AddressResult:
    return await _change(address_id, "archive", body, key, db, customer)


@router.post("/{address_id}/default")
async def set_default(
    address_id: UUID,
    body: AddressRevision,
    key: RequestId,
    db: Db,
    customer: Customer,
) -> AddressResult:
    return await _change(address_id, "default", body, key, db, customer)


@router.get("/{address_id}/serviceability")
async def serviceability(address_id: UUID, db: Db, customer: Customer) -> OperationalAvailability:
    address = await owned_address(db, customer.user_id, address_id, active=True)
    return (await select_delivery_store(db, address.postal_code, datetime.now(UTC))).service


@router.get("/{address_id}/delivery-estimate")
async def estimate(
    address_id: UUID,
    db: Db,
    customer: Customer,
    order_count: Annotated[int, Query(ge=1, le=100)] = 1,
    item_units: Annotated[int, Query(ge=1, le=100_000)] = 1,
) -> DeliveryEstimate:
    address = await owned_address(db, customer.user_id, address_id, active=True)
    return await delivery_estimate(
        db, address.postal_code, datetime.now(UTC), order_count, item_units
    )
