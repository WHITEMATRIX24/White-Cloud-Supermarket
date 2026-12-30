from datetime import UTC, datetime, timedelta
from typing import Literal
from uuid import UUID

from pydantic import BaseModel, ConfigDict, Field
from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession

from app.core.config import settings
from app.core.problems import CommandProblem
from app.modules.assisted_orders.models import (
    AssistedOrderSession,
    AssistedPaymentMessage,
    AssistedSessionCancellation,
    DoorCollection,
)
from app.modules.audit.service import record_event
from app.modules.delivery_capacity.allocations import assigned_window
from app.modules.identity.address_models import CustomerAddress
from app.modules.identity.addresses import lock_address_owner, owned_address
from app.modules.identity.customer_models import CustomerProfile
from app.modules.identity.models import User
from app.modules.orders import carts, quotes
from app.modules.orders.checkout import OrderRef, PlaceOrder, place_order
from app.modules.orders.confirmation import confirm_capture
from app.modules.orders.models import Order
from app.modules.platform.serviceability import serving_areas


class SessionView(BaseModel):
    model_config = ConfigDict(from_attributes=True)
    id: UUID
    expires_at: datetime
    consented_at: datetime | None


class SavedAddress(BaseModel):
    model_config = ConfigDict(from_attributes=True)
    id: UUID
    label: str
    building: str
    street: str
    locality: str
    city: str
    postal_code: str


class Confirmation(PlaceOrder):
    customer_confirmed: Literal[True]
    payable_paise: int = Field(strict=True, gt=0)
    mode: Literal["HOSTED_SMS", "PAY_AT_DOOR"]


class AssistedOrderView(OrderRef):
    payment_status: Literal["PENDING", "COLLECTION_DUE"]
    payment_link_queued: bool


async def exact_lookup(
    db: AsyncSession, agent: UUID, store: UUID, phone: str, key: UUID
) -> SessionView | None:
    customer_id = await db.scalar(
        select(CustomerProfile.user_id)
        .join(User, User.id == CustomerProfile.user_id)
        .where(CustomerProfile.phone_e164 == phone, User.status == "ACTIVE")
    )
    if customer_id is None:
        record_event(
            db,
            action="assisted.lookup",
            outcome="SUCCESS",
            target_type="store",
            target_id=store,
            store_id=store,
            actor_user_id=agent,
            request_id=key,
            facts={"matched": False},
        )
        return None
    now = datetime.now(UTC)
    session = AssistedOrderSession(
        customer_id=customer_id,
        agent_id=agent,
        store_id=store,
        created_at=now,
        expires_at=now + timedelta(minutes=settings.assisted_session_minutes),
    )
    db.add(session)
    await db.flush()
    audit_session(db, session, "lookup", key)
    return SessionView.model_validate(session)


async def scoped_session(
    db: AsyncSession,
    agent: UUID,
    store: UUID,
    session_id: UUID,
    *,
    require_consent: bool = True,
    editable: bool = True,
) -> AssistedOrderSession:
    row = await db.scalar(
        select(AssistedOrderSession)
        .join(User, User.id == AssistedOrderSession.customer_id)
        .where(
            AssistedOrderSession.id == session_id,
            AssistedOrderSession.agent_id == agent,
            AssistedOrderSession.store_id == store,
            User.status == "ACTIVE",
        )
        .with_for_update(of=AssistedOrderSession)
    )
    if row is None:
        raise CommandProblem(404, "ASSISTED_SESSION_NOT_FOUND")
    if await db.get(AssistedSessionCancellation, row.id) is not None:
        raise CommandProblem(409, "ASSISTED_SESSION_CANCELLED")
    if row.expires_at <= datetime.now(UTC):
        raise CommandProblem(409, "ASSISTED_SESSION_EXPIRED")
    if require_consent and row.consented_at is None:
        raise CommandProblem(409, "ASSISTED_CONSENT_REQUIRED")
    if editable and row.order_id is not None:
        raise CommandProblem(409, "ASSISTED_ORDER_ALREADY_PLACED")
    return row


def audit_session(db: AsyncSession, row: AssistedOrderSession, action: str, key: UUID) -> None:
    record_event(
        db,
        action=f"assisted.{action}",
        outcome="SUCCESS",
        target_type="assisted_order_session",
        target_id=row.id,
        actor_user_id=row.agent_id,
        store_id=row.store_id,
        request_id=key,
    )


async def saved_addresses(db: AsyncSession, session: AssistedOrderSession) -> list[SavedAddress]:
    result = []
    areas_by_postal = {}
    for address in await db.scalars(
        select(CustomerAddress)
        .where(
            CustomerAddress.customer_id == session.customer_id,
            CustomerAddress.archived_at.is_(None),
        )
        .order_by(CustomerAddress.is_default.desc(), CustomerAddress.id)
    ):
        if address.postal_code not in areas_by_postal:
            areas_by_postal[address.postal_code] = {
                area.store_id for area in await serving_areas(db, address.postal_code)
            }
        if session.store_id in areas_by_postal[address.postal_code]:
            result.append(SavedAddress.model_validate(address))
    return result


async def select_address(
    db: AsyncSession, session: AssistedOrderSession, body: carts.CartCreate, key: UUID
) -> carts.CartReference:
    if session.cart_id:
        await lock_address_owner(db, session.customer_id)
        address = await owned_address(db, session.customer_id, body.address_id, active=True)
        if not any(
            a.store_id == session.store_id for a in await serving_areas(db, address.postal_code)
        ):
            raise CommandProblem(409, "ADDRESS_UNSERVICEABLE")
        current = await carts.cart_query(
            db, session.customer_id, session.cart_id, lock=True, channel="PHONE"
        )
        await carts.require_editable_cart(db, current, current.revision)
        current.address_id = address.id
        cart = await carts._edited(db, current, datetime.now(UTC), key, "address")
    else:
        cart = await carts.create_cart(
            db, session.customer_id, body, key, assisted_store=session.store_id
        )
    session.cart_id = cart.id
    session.quote_id = None
    audit_session(db, session, "address_select", key)
    return cart


def require_cart(session: AssistedOrderSession) -> UUID:
    if session.cart_id is None:
        raise CommandProblem(409, "ASSISTED_ADDRESS_REQUIRED")
    return session.cart_id


async def place_assisted_order(
    db: AsyncSession, session: AssistedOrderSession, body: Confirmation, key: UUID
) -> AssistedOrderView:
    if body.quote_id != session.quote_id:
        raise CommandProblem(409, "ASSISTED_QUOTE_REQUIRED")
    quote = await quotes.owned_quote(db, session.customer_id, body.quote_id, channel="PHONE")
    if quote.payable_paise != body.payable_paise:
        raise CommandProblem(409, "ASSISTED_TOTAL_CHANGED")
    if quote.payable_paise > settings.assisted_max_order_paise:
        raise CommandProblem(409, "ASSISTED_ORDER_VALUE_LIMIT")
    at_door = body.mode == "PAY_AT_DOOR"
    if at_door and session.store_id not in settings.assisted_pay_at_door_store_ids:
        raise CommandProblem(403, "PAY_AT_DOOR_DISABLED")
    reference = await place_order(
        db,
        session.customer_id,
        key,
        body,
        channel="PHONE",
        staff_id=session.agent_id,
    )
    now = datetime.now(UTC)
    session.order_id = reference.id
    session.confirmed_at = now
    audit_session(db, session, "order_confirm", key)
    if at_door:
        order = await db.get(Order, reference.id)
        outcome = await confirm_capture(db, order, now, key, collection_by=session.agent_id)
        if outcome != "CONFIRMED":
            raise CommandProblem(409, outcome)
        window = await assigned_window(db, order.id)
        if window is None:
            raise CommandProblem(409, "CAPACITY_RECONCILIATION_REQUIRED")
        db.add(
            DoorCollection(
                order_id=order.id,
                authorized_by=session.agent_id,
                amount_paise=order.payable_paise,
                authorized_at=now,
                due_at=window.ends_at,
            )
        )
        reference = OrderRef.model_validate(order)
    else:
        db.add(
            AssistedPaymentMessage(
                order_id=reference.id,
                session_id=session.id,
                expires_at=reference.reservation_deadline,
            )
        )
    return AssistedOrderView(
        **reference.model_dump(),
        payment_status="COLLECTION_DUE" if at_door else "PENDING",
        payment_link_queued=not at_door,
    )
