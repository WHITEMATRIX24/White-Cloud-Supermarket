"""Desk-owned order management; accepted checkout snapshots stay immutable."""

from datetime import UTC, datetime, timedelta
from typing import Literal

from pydantic import BaseModel, Field
from sqlalchemy import select

from app.core.config import settings
from app.core.problems import CommandProblem
from app.modules.assisted_orders import service
from app.modules.assisted_orders.models import (
    AssistedOrderSession,
    AssistedPaymentMessage,
    DoorCollection,
)
from app.modules.audit.service import record_event
from app.modules.fulfilment.cancellation import complete_cancellation
from app.modules.fulfilment.models import PickTask
from app.modules.identity.addresses import lock_address_owner
from app.modules.identity.models import User
from app.modules.orders import carts
from app.modules.orders.checkout import OrderRef
from app.modules.orders.lifecycle import _end_hold, lock_order, order_items
from app.modules.orders.models import CartItem, CheckoutQuote, Order


class ManageOrder(BaseModel):
    order: OrderRef
    payable_paise: int
    items: list[dict]
    payment_mode: str
    can_edit: bool
    can_cancel: bool
    can_resend: bool
    window_start: datetime
    window_end: datetime


class ManageAction(carts.EditRevision):
    customer_confirmed: Literal[True]
    call_ref: str = Field(pattern=r"^[A-Za-z][A-Za-z0-9_-]{3,79}$")


class RevisionResult(BaseModel):
    session: service.SessionView
    replaced_reference: str


async def scoped_order(db, agent, store, sid, *, lock=False):
    stmt = (
        select(AssistedOrderSession)
        .join(User, User.id == AssistedOrderSession.customer_id)
        .where(
            AssistedOrderSession.id == sid,
            AssistedOrderSession.agent_id == agent,
            AssistedOrderSession.store_id == store,
            AssistedOrderSession.order_id.is_not(None),
            AssistedOrderSession.consented_at.is_not(None),
            User.status == "ACTIVE",
        )
    )
    if lock:
        stmt = stmt.with_for_update(of=AssistedOrderSession)
    session = await db.scalar(stmt)
    if session is None:
        raise CommandProblem(404, "ASSISTED_ORDER_NOT_FOUND")
    order = await (
        lock_order(db, session.order_id, store) if lock else db.get(Order, session.order_id)
    )
    if (
        order is None
        or order.channel != "PHONE"
        or order.customer_id != session.customer_id
        or order.store_id != store
    ):
        raise CommandProblem(404, "ASSISTED_ORDER_NOT_FOUND")
    return session, order


async def eligible(db, order):
    if order.status == "PENDING_PAYMENT" and datetime.now(UTC) < order.reservation_deadline:
        return True
    if order.status != "CONFIRMED":
        return False
    collection = await db.get(DoorCollection, order.id)
    task = await db.scalar(select(PickTask).where(PickTask.order_id == order.id))
    return bool(
        collection
        and collection.state == "COLLECTION_DUE"
        and task
        and task.state in ("QUEUED", "ASSIGNED")
    )


async def detail(db, agent, store, sid):
    _, order = await scoped_order(db, agent, store, sid)
    collection = await db.get(DoorCollection, order.id)
    link = await db.get(AssistedPaymentMessage, order.id)
    allowed = await eligible(db, order)
    return ManageOrder(
        order=OrderRef.model_validate(order),
        payable_paise=order.payable_paise,
        items=[
            {"name": i.name, "quantity": i.quantity, "gross_paise": i.gross_paise}
            for i in await order_items(db, order.id)
        ],
        payment_mode="PAY_AT_DOOR" if collection else "HOSTED_SMS",
        can_edit=allowed,
        can_cancel=allowed,
        can_resend=bool(
            order.status == "PENDING_PAYMENT"
            and link
            and link.state in ("SENT", "REVIEW")
            and datetime.now(UTC) < link.expires_at
        ),
        window_start=order.window_start,
        window_end=order.window_end,
    )


def audit(db, order, agent, key, action, call_ref, **facts):
    record_event(
        db,
        action="assisted.order." + action,
        outcome="SUCCESS",
        target_type="order",
        target_id=order.id,
        actor_user_id=agent,
        store_id=order.store_id,
        request_id=key,
        facts={"call_ref": call_ref, **facts},
    )


async def close(db, session, order, body, key, reason):
    if order.revision != body.expected_revision:
        raise CommandProblem(409, "ORDER_REVISION_CONFLICT")
    if not await eligible(db, order):
        raise CommandProblem(409, "ASSISTED_ORDER_CHANGE_REQUIRES_MANAGER")
    if order.status == "PENDING_PAYMENT":
        await _end_hold(db, order, datetime.now(UTC), key, "CANCELLED", reason, session.agent_id)
    else:
        task = await db.scalar(
            select(PickTask).where(PickTask.order_id == order.id).with_for_update()
        )
        if task is None or task.state not in ("QUEUED", "ASSIGNED"):
            raise CommandProblem(409, "ASSISTED_ORDER_CHANGE_REQUIRES_MANAGER")
        await complete_cancellation(db, order, task, session.agent_id, key, reason)
    link = await db.get(AssistedPaymentMessage, order.id, with_for_update=True)
    if link and link.state != "EXPIRED":
        link.state = "EXPIRED"
    audit(db, order, session.agent_id, key, "cancel", body.call_ref, reason=reason)
    await db.flush()
    return OrderRef.model_validate(order)


async def cancel(db, agent, store, sid, body, key):
    session, order = await scoped_order(db, agent, store, sid, lock=True)
    return await close(db, session, order, body, key, "DESK_CUSTOMER_CANCELLED")


async def revise(db, agent, store, sid, body, key):
    # Address owner lock precedes store/order locks, as in normal checkout.
    original, _ = await scoped_order(db, agent, store, sid)
    await lock_address_owner(db, original.customer_id)
    session, order = await scoped_order(db, agent, store, sid, lock=True)
    quote = await db.get(CheckoutQuote, order.quote_id)
    lines = await order_items(db, order.id)
    # Create the replacement cart in the same transaction; rollback leaves old order intact.
    cart = await carts.create_cart(
        db,
        session.customer_id,
        carts.CartCreate(address_id=quote.address_id),
        key,
        assisted_store=store,
    )
    for item in lines:
        db.add(
            CartItem(
                cart_id=cart.id,
                sku_id=item.sku_id,
                quantity=item.quantity,
                advisory_price_paise=item.unit_price_paise,
            )
        )
    await close(db, session, order, body, key, "DESK_CUSTOMER_REVISION")
    now = datetime.now(UTC)
    new = AssistedOrderSession(
        customer_id=session.customer_id,
        agent_id=agent,
        store_id=store,
        cart_id=cart.id,
        call_ref=body.call_ref,
        consented_at=now,
        created_at=now,
        expires_at=now + timedelta(minutes=settings.assisted_session_minutes),
    )
    db.add(new)
    await db.flush()
    audit(db, order, agent, key, "revise", body.call_ref, replacement_session_id=str(new.id))
    return RevisionResult(
        session=service.SessionView.model_validate(new), replaced_reference=order.public_ref
    )


async def resend(db, agent, store, sid, body, key):
    _, order = await scoped_order(db, agent, store, sid, lock=True)
    if order.revision != body.expected_revision:
        raise CommandProblem(409, "ORDER_REVISION_CONFLICT")
    link = await db.get(AssistedPaymentMessage, order.id, with_for_update=True)
    if (
        order.status != "PENDING_PAYMENT"
        or not link
        or link.state not in ("SENT", "REVIEW")
        or datetime.now(UTC) >= link.expires_at
    ):
        raise CommandProblem(409, "PAYMENT_LINK_NOT_RESENDABLE")
    link.state = "QUEUED"
    link.claimed_at = None
    audit(db, order, agent, key, "resend", body.call_ref)
    await db.flush()
    return OrderRef.model_validate(order)
