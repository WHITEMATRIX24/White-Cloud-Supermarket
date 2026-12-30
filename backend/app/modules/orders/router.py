from datetime import UTC, datetime
from typing import Annotated, Literal
from uuid import UUID

from fastapi import APIRouter, Depends, Query
from pydantic import BaseModel, ConfigDict
from sqlalchemy import select

from app.core.idempotency import commit_command
from app.core.problems import CommandProblem
from app.modules.catalogue.cart_display import cart_thumbnail
from app.modules.catalogue.router import WRITE_ERRORS, Actor, Db, RequestId, WorkflowRoute
from app.modules.delivery_capacity.allocations import assigned_window
from app.modules.delivery_capacity.models import CapacityAllocation
from app.modules.fulfilment.cancellation import customer_cancel
from app.modules.identity.address_router import Customer, private_address_response
from app.modules.identity.addresses import AddressView
from app.modules.identity.authorization import PermissionCode, has_permission
from app.modules.inventory.reservation_reads import ReservationGeneration, reservation_generations
from app.modules.orders import carts, quotes
from app.modules.orders.checkout import OrderRef, PlaceOrder, place_order, require_checkout_enabled
from app.modules.orders.lifecycle import order_items, owner_order
from app.modules.orders.models import Order, OrderException, OrderHistory, OrderState
from app.modules.orders.packs import OrderedPack, order_packs
from app.modules.taxation import commerce as taxation

router = APIRouter(
    route_class=WorkflowRoute,
    tags=["commerce"],
    responses=WRITE_ERRORS,
    dependencies=[Depends(private_address_response)],
)
Limit = Annotated[int, Query(ge=1, le=100)]
MANAGER = "/manager/stores/{store_id}"


class Page[T](BaseModel):
    items: list[T]
    next_after: UUID | None = None


class OrderSummary(OrderRef):
    store_id: UUID
    service_area_id: UUID
    channel: carts.CartChannel
    created_at: datetime
    window_start: datetime
    window_end: datetime
    safety_blocked: bool
    payable_paise: int


class HistoryView(BaseModel):
    model_config = ConfigDict(from_attributes=True)
    revision: int
    from_status: OrderState | None
    to_status: OrderState
    reason: str
    created_at: datetime


class ItemView(quotes.QuotedLine):
    model_config = ConfigDict(from_attributes=True)
    tax: taxation.TaxAmounts
    cancelled_quantity: int
    fulfilled_quantity: int


class CapacityAssignment(BaseModel):
    model_config = ConfigDict(from_attributes=True)
    id: UUID
    starts_at: datetime
    ends_at: datetime


class OrderDetail(OrderSummary):
    packs: list[OrderedPack] = []
    address: AddressView
    merchandise_paise: int
    delivery_fee_paise: int
    tax_added_paise: int
    tax_paise: int
    delivery: quotes.QuotedDelivery
    items: list[ItemView]
    history: list[HistoryView]
    current_capacity_window: CapacityAssignment | None = None


class IssueView(BaseModel):
    model_config = ConfigDict(from_attributes=True)
    id: UUID
    order_id: UUID
    code: str
    short_units: int | None
    resource_id: UUID
    request_id: UUID
    created_at: datetime


class CapacityView(BaseModel):
    model_config = ConfigDict(from_attributes=True)
    id: UUID
    order_id: UUID
    window_id: UUID
    orders: int
    item_units: int
    state: Literal["HELD", "COMMITTED", "CONSUMED", "RELEASED"]
    created_at: datetime
    released_at: datetime | None


class ManagerOrderDetail(OrderDetail):
    quote_id: UUID
    reservations: list[ReservationGeneration]
    capacity_allocations: list[CapacityView]


class TaxConfigRef(BaseModel):
    model_config = ConfigDict(from_attributes=True)
    id: UUID
    revision: int


async def _customer(db: Db, actor: Customer, *, orders: bool = False) -> None:
    permission = PermissionCode.CUSTOMER_ORDERS if orders else PermissionCode.CUSTOMER_CHECKOUT
    if not await has_permission(db, actor, permission, resource_user_id=actor.user_id):
        raise CommandProblem(403, "COMMERCE_SCOPE_DENIED")


async def _staff(db: Db, actor: Actor, permission: PermissionCode, store_id: UUID | None = None):
    if not await has_permission(db, actor, permission, store_id=store_id):
        raise CommandProblem(403, "STORE_SCOPE_DENIED")


async def _page(db: Db, model, query, view, after: UUID | None, limit: int):
    if after:
        query = query.where(model.id > after)
    rows = list(await db.scalars(query.order_by(model.id).limit(limit + 1)))
    return Page(
        items=[view.model_validate(row) for row in rows[:limit]],
        next_after=rows[limit - 1].id if len(rows) > limit else None,
    )


@router.get("/cart")
async def read_cart(db: Db, actor: Customer) -> carts.CartView:
    await _customer(db, actor)
    return await carts.display_cart(
        db, await carts.cart_query(db, actor.user_id), datetime.now(UTC)
    )


@router.get("/cart/{cart_id}/items/{sku_id}/thumbnail")
async def basket_thumbnail(cart_id: UUID, sku_id: UUID, db: Db, actor: Customer) -> dict[str, str]:
    await _customer(db, actor)
    cart = await carts.cart_query(db, actor.user_id)
    if cart.id != cart_id:
        raise CommandProblem(404, "CART_NOT_FOUND")
    line = await db.get(carts.CartItem, (cart_id, sku_id))
    if not line:
        raise CommandProblem(404, "CART_ITEM_NOT_FOUND")
    return {"image": await cart_thumbnail(db, cart.store_id, sku_id, line.display_snapshot)}


@router.post("/cart", status_code=201)
async def create_cart(
    body: carts.CartCreate, key: RequestId, db: Db, actor: Customer
) -> carts.CartReference:
    await _customer(db, actor)
    return await commit_command(
        db,
        actor.user_id,
        key,
        "commerce:cart:create",
        body,
        carts.CartReference,
        lambda: carts.create_cart(db, actor.user_id, body, key),
    )


@router.put("/cart/{cart_id}/address")
async def select_address(
    cart_id: UUID,
    body: carts.ChangeAddress,
    key: RequestId,
    db: Db,
    actor: Customer,
) -> carts.CartReference:
    await _customer(db, actor)
    return await commit_command(
        db,
        actor.user_id,
        key,
        f"commerce:cart:{cart_id}:address",
        body,
        carts.CartReference,
        lambda: carts.change_address(db, actor.user_id, cart_id, body, key),
    )


@router.post("/cart/{cart_id}/items")
async def add_item(
    cart_id: UUID,
    body: carts.AddItem,
    key: RequestId,
    db: Db,
    actor: Customer,
) -> carts.CartReference:
    await _customer(db, actor)
    return await commit_command(
        db,
        actor.user_id,
        key,
        f"commerce:cart:{cart_id}:add",
        body,
        carts.CartReference,
        lambda: carts.change_line(db, actor.user_id, cart_id, body.sku_id, "add", body, key),
    )


@router.put("/cart/{cart_id}/items/{sku_id}")
async def update_item(
    cart_id: UUID,
    sku_id: UUID,
    body: carts.SetQuantity,
    key: RequestId,
    db: Db,
    actor: Customer,
) -> carts.CartReference:
    await _customer(db, actor)
    return await commit_command(
        db,
        actor.user_id,
        key,
        f"commerce:cart:{cart_id}:{sku_id}:update",
        body,
        carts.CartReference,
        lambda: carts.change_line(db, actor.user_id, cart_id, sku_id, "update", body, key),
    )


@router.post("/cart/{cart_id}/items/{sku_id}/remove")
async def remove_item(
    cart_id: UUID,
    sku_id: UUID,
    body: carts.EditRevision,
    key: RequestId,
    db: Db,
    actor: Customer,
) -> carts.CartReference:
    await _customer(db, actor)
    return await commit_command(
        db,
        actor.user_id,
        key,
        f"commerce:cart:{cart_id}:{sku_id}:remove",
        body,
        carts.CartReference,
        lambda: carts.change_line(db, actor.user_id, cart_id, sku_id, "remove", body, key),
    )


@router.post("/checkout/quote", status_code=201)
async def create_quote(
    body: quotes.QuoteRequest,
    key: RequestId,
    db: Db,
    actor: Customer,
) -> quotes.QuoteView:
    await _customer(db, actor)
    return await commit_command(
        db,
        actor.user_id,
        key,
        "commerce:quote:create",
        body,
        quotes.QuoteView,
        lambda: quotes.create_quote(db, actor.user_id, key, body),
    )


@router.get("/checkout/quote/{quote_id}")
async def read_quote(quote_id: UUID, db: Db, actor: Customer) -> quotes.QuoteView:
    await _customer(db, actor)
    return quotes.quote_view(await quotes.owned_quote(db, actor.user_id, quote_id))


@router.post("/orders", status_code=201)
async def checkout(body: PlaceOrder, key: RequestId, db: Db, actor: Customer) -> OrderRef:
    await _customer(db, actor)
    require_checkout_enabled()
    return await commit_command(
        db,
        actor.user_id,
        key,
        "commerce:order:place",
        body,
        OrderRef,
        lambda: place_order(db, actor.user_id, key, body),
    )


@router.get("/orders")
async def orders(
    db: Db, actor: Customer, after: UUID | None = None, limit: Limit = 25
) -> Page[OrderSummary]:
    await _customer(db, actor, orders=True)
    return await _page(
        db,
        Order,
        select(Order).where(Order.customer_id == actor.user_id),
        OrderSummary,
        after,
        limit,
    )


@router.get("/orders/{order_id}")
async def detail(order_id: UUID, db: Db, actor: Customer) -> OrderDetail:
    await _customer(db, actor, orders=True)
    return await _order_detail(db, await owner_order(db, actor.user_id, order_id))


async def _order_detail(db: Db, row: Order) -> OrderDetail:
    summary = OrderSummary.model_validate(row)
    window = await assigned_window(db, row.id)
    history = await db.scalars(
        select(OrderHistory).where(OrderHistory.order_id == row.id).order_by(OrderHistory.revision)
    )
    return OrderDetail(
        packs=await order_packs(db, row),
        **summary.model_dump(),
        address=AddressView.model_validate(row.address_snapshot),
        merchandise_paise=row.merchandise_paise,
        delivery_fee_paise=row.delivery_fee_paise,
        tax_added_paise=row.tax_added_paise,
        tax_paise=row.tax_paise,
        delivery=quotes.QuotedDelivery.model_validate(row.delivery_tax_snapshot["delivery"]),
        items=[
            ItemView(
                sku_id=item.sku_id,
                name=item.name,
                combo_sku_id=item.combo_sku_id,
                combo_name=item.combo_name,
                product_version_id=item.product_version_id,
                label_version_id=item.label_version_id,
                price_version_id=item.price_version_id,
                unit_price_paise=item.unit_price_paise,
                mrp_paise=item.mrp_paise,
                quantity=item.quantity,
                tax=taxation.TaxAmounts.model_validate(item.tax_snapshot),
                cancelled_quantity=item.cancelled_quantity,
                fulfilled_quantity=item.fulfilled_quantity,
            )
            for item in await order_items(db, row.id)
        ],
        history=[HistoryView.model_validate(event) for event in history],
        current_capacity_window=CapacityAssignment.model_validate(window) if window else None,
    )


@router.post("/orders/{order_id}/cancel")
async def cancel(
    order_id: UUID,
    body: carts.EditRevision,
    key: RequestId,
    db: Db,
    actor: Customer,
) -> OrderRef:
    await _customer(db, actor, orders=True)
    return await commit_command(
        db,
        actor.user_id,
        key,
        f"commerce:order:{order_id}:cancel",
        body,
        OrderRef,
        lambda: customer_cancel(db, actor.user_id, order_id, body, key),
    )


@router.get(MANAGER + "/orders")
async def store_orders(
    store_id: UUID,
    db: Db,
    actor: Actor,
    after: UUID | None = None,
    limit: Limit = 25,
    state: OrderState | None = None,
    q: Annotated[str | None, Query(min_length=2, max_length=48)] = None,
    sort_by: Literal["created_at", "public_ref", "payable_paise", "status", "window_start"]
    | None = None,
    direction: Literal["asc", "desc"] = "asc",
    offset: Annotated[int, Query(ge=0, le=1000000)] = 0,
    from_date: datetime | None = None,
    through_date: datetime | None = None,
    channel: Literal["APP", "PHONE"] | None = None,
) -> Page[OrderSummary]:
    await _staff(db, actor, PermissionCode.FULFILMENT_MONITOR, store_id)
    query = select(Order).where(Order.store_id == store_id)
    if state:
        query = query.where(Order.status == state)
    if q:
        query = query.where(Order.public_ref.icontains(q, autoescape=True))
    if channel:
        query = query.where(Order.channel == channel)
    for bound, column_filter in (
        (from_date, lambda v: Order.created_at >= v),
        (through_date, lambda v: Order.created_at < v),
    ):
        if bound:
            if bound.tzinfo is None:
                raise CommandProblem(422, "TIMEZONE_REQUIRED")
            query = query.where(column_filter(bound))
    if from_date and through_date and from_date >= through_date:
        raise CommandProblem(422, "INVALID_DATE_RANGE")
    if sort_by or offset:
        if after:
            raise CommandProblem(422, "PAGINATION_MODE_CONFLICT")
        col = {
            "created_at": Order.created_at,
            "public_ref": Order.public_ref,
            "payable_paise": Order.payable_paise,
            "status": Order.status,
            "window_start": Order.window_start,
        }[sort_by or "created_at"]
        result = (
            await db.scalars(
                query.order_by(
                    (col.asc() if direction == "asc" else col.desc()).nulls_last(), Order.id
                )
                .offset(offset)
                .limit(limit + 1)
            )
        ).all()
        return Page(
            items=[OrderSummary.model_validate(row) for row in result[:limit]],
            next_after=result[limit - 1].id if len(result) > limit else None,
        )
    return await _page(db, Order, query, OrderSummary, after, limit)


@router.get(MANAGER + "/orders/{order_id}", dependencies=[Depends(private_address_response)])
async def store_order(store_id: UUID, order_id: UUID, db: Db, actor: Actor) -> ManagerOrderDetail:
    await _staff(db, actor, PermissionCode.FULFILMENT_MONITOR, store_id)
    row = await db.scalar(select(Order).where(Order.id == order_id, Order.store_id == store_id))
    if row is None:
        raise CommandProblem(404, "ORDER_NOT_FOUND")
    allocations = await db.scalars(
        select(CapacityAllocation)
        .where(CapacityAllocation.store_id == store_id, CapacityAllocation.order_id == order_id)
        .order_by(CapacityAllocation.created_at, CapacityAllocation.id)
    )
    return ManagerOrderDetail(
        **(await _order_detail(db, row)).model_dump(),
        quote_id=row.quote_id,
        reservations=await reservation_generations(db, store_id, order_id),
        capacity_allocations=[CapacityView.model_validate(item) for item in allocations],
    )


@router.get(MANAGER + "/order-exceptions")
async def order_exceptions(
    store_id: UUID,
    db: Db,
    actor: Actor,
    after: UUID | None = None,
    limit: Limit = 25,
) -> Page[IssueView]:
    await _staff(db, actor, PermissionCode.FULFILMENT_MONITOR, store_id)
    return await _page(
        db,
        OrderException,
        select(OrderException).where(OrderException.store_id == store_id),
        IssueView,
        after,
        limit,
    )


@router.get(MANAGER + "/capacity-allocations")
async def capacity_allocations(
    store_id: UUID,
    db: Db,
    actor: Actor,
    after: UUID | None = None,
    limit: Limit = 25,
) -> Page[CapacityView]:
    await _staff(db, actor, PermissionCode.DELIVERY_MONITOR, store_id)
    return await _page(
        db,
        CapacityAllocation,
        select(CapacityAllocation).where(CapacityAllocation.store_id == store_id),
        CapacityView,
        after,
        limit,
    )


@router.post("/admin/product-tax-profiles", status_code=201)
async def product_tax(
    body: taxation.ProductTaxInput,
    key: RequestId,
    db: Db,
    actor: Actor,
) -> TaxConfigRef:
    await _staff(db, actor, PermissionCode.PLATFORM_RULES)

    async def execute() -> TaxConfigRef:
        return TaxConfigRef.model_validate(
            await taxation.create_product_profile(db, actor.user_id, key, body)
        )

    return await commit_command(
        db, actor.user_id, key, "commerce:product-tax", body, TaxConfigRef, execute
    )


@router.post("/admin/stores/{store_id}/commerce-tax-contexts", status_code=201)
async def store_tax(
    store_id: UUID,
    body: taxation.StoreTaxInput,
    key: RequestId,
    db: Db,
    actor: Actor,
) -> TaxConfigRef:
    await _staff(db, actor, PermissionCode.PLATFORM_RULES, store_id)

    async def execute() -> TaxConfigRef:
        return TaxConfigRef.model_validate(
            await taxation.create_store_context(db, store_id, actor.user_id, key, body)
        )

    return await commit_command(
        db, actor.user_id, key, f"commerce:store-tax:{store_id}", body, TaxConfigRef, execute
    )
