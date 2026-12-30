from datetime import UTC, datetime
from typing import Literal
from uuid import UUID, uuid4

from fastapi import APIRouter, Depends, Request
from pydantic import BaseModel, Field
from redis.exceptions import RedisError
from sqlalchemy import or_, select

from app.core.config import settings
from app.core.idempotency import commit_command
from app.core.problems import CommandProblem
from app.modules.assisted_orders import manage, service
from app.modules.assisted_orders.models import (
    AssistedOrderSession,
    AssistedPaymentMessage,
    AssistedSessionCancellation,
    DoorCollection,
)
from app.modules.audit.service import record_event
from app.modules.catalogue.router import WRITE_ERRORS, Actor, Db, RequestId, WorkflowRoute
from app.modules.identity.address_router import private_address_response
from app.modules.identity.authorization import PermissionCode
from app.modules.identity.login_limits import allow_attempts, login_redis
from app.modules.identity.models import User
from app.modules.orders import carts, quotes
from app.modules.orders.checkout import require_checkout_enabled
from app.modules.orders.models import Order
from app.modules.orders.router import Limit, _staff
from app.modules.platform.stores import is_active_store


def _require_assisted() -> None:
    require_checkout_enabled()
    if not settings.assisted_checkout_enabled:
        raise CommandProblem(403, "ASSISTED_CHECKOUT_DISABLED")


router = APIRouter(
    prefix="/call-desk/stores/{store_id}/assisted",
    route_class=WorkflowRoute,
    tags=["assisted orders"],
    responses=WRITE_ERRORS,
    dependencies=[Depends(private_address_response), Depends(_require_assisted)],
)


class PhoneLookup(carts.Body):
    phone_e164: str = Field(pattern=r"^\+[1-9][0-9]{7,14}$")


class Consent(carts.Body):
    identity_confirmed: Literal[True]
    customer_consented: Literal[True]
    call_ref: str = Field(pattern=r"^[A-Za-z][A-Za-z0-9_-]{3,79}$")


class LineEdit(carts.EditRevision):
    action: Literal["add", "update", "remove"]
    quantity: int | None = Field(default=None, strict=True, ge=1, le=99)


class AssistedPolicy(BaseModel):
    max_order_paise: int
    session_minutes: int
    payment_modes: list[Literal["HOSTED_SMS", "PAY_AT_DOOR"]]


class AssistedMonitor(service.SessionView):
    confirmed_at: datetime | None
    order_reference: str | None
    order_status: str | None
    payable_paise: int | None
    payment_link_status: str | None
    collection_status: str | None


class AssistedRecovery(service.SessionView):
    cart: carts.CartView | None


@router.get("/policy")
async def policy(store_id: UUID, db: Db, actor: Actor) -> AssistedPolicy:
    await _staff(db, actor, PermissionCode.ASSISTED_ORDER, store_id)
    if not await is_active_store(db, store_id):
        raise CommandProblem(404, "STORE_NOT_FOUND")
    modes: list[Literal["HOSTED_SMS", "PAY_AT_DOOR"]] = ["HOSTED_SMS"]
    if store_id in settings.assisted_pay_at_door_store_ids:
        modes.append("PAY_AT_DOOR")
    return AssistedPolicy(
        max_order_paise=settings.assisted_max_order_paise,
        session_minutes=settings.assisted_session_minutes,
        payment_modes=modes,
    )


@router.get("/sessions")
async def monitor_sessions(
    store_id: UUID, db: Db, actor: Actor, limit: Limit = 25
) -> list[AssistedMonitor]:
    await _staff(db, actor, PermissionCode.ASSISTED_ORDER, store_id)
    now = datetime.now(UTC)
    rows = await db.execute(
        select(AssistedOrderSession, Order, AssistedPaymentMessage, DoorCollection)
        .join(User, User.id == AssistedOrderSession.customer_id)
        .outerjoin(Order, Order.id == AssistedOrderSession.order_id)
        .outerjoin(AssistedPaymentMessage, AssistedPaymentMessage.order_id == Order.id)
        .outerjoin(DoorCollection, DoorCollection.order_id == Order.id)
        .where(
            AssistedOrderSession.agent_id == actor.user_id,
            AssistedOrderSession.store_id == store_id,
            ~select(AssistedSessionCancellation.session_id)
            .where(AssistedSessionCancellation.session_id == AssistedOrderSession.id)
            .exists(),
            or_(
                AssistedOrderSession.order_id.is_not(None),
                (AssistedOrderSession.expires_at > now) & (User.status == "ACTIVE"),
            ),
        )
        .order_by(AssistedOrderSession.created_at.desc(), AssistedOrderSession.id.desc())
        .limit(limit)
    )
    return [
        AssistedMonitor(
            id=session.id,
            expires_at=session.expires_at,
            consented_at=session.consented_at,
            confirmed_at=session.confirmed_at,
            order_reference=order.public_ref if order else None,
            order_status=order.status if order else None,
            payable_paise=order.payable_paise if order else None,
            payment_link_status=(
                "EXPIRED"
                if link.expires_at <= now and link.state in {"QUEUED", "SENT"}
                else link.state
            )
            if link
            else None,
            collection_status=collection.state if collection else None,
        )
        for session, order, link, collection in rows
    ]


@router.get("/sessions/{session_id}")
async def recover_session(
    store_id: UUID, session_id: UUID, db: Db, actor: Actor
) -> AssistedRecovery:
    await _staff(db, actor, PermissionCode.ASSISTED_ORDER, store_id)
    session = await service.scoped_session(
        db, actor.user_id, store_id, session_id, require_consent=False
    )
    cart = None
    if session.consented_at is not None and session.cart_id is not None:
        current = await carts.cart_query(db, session.customer_id, session.cart_id, channel="PHONE")
        cart = await carts.display_cart(db, current, datetime.now(UTC))
    return AssistedRecovery(
        id=session.id,
        expires_at=session.expires_at,
        consented_at=session.consented_at,
        cart=cart,
    )


@router.post("/sessions/{session_id}/cancel")
async def cancel_session(
    store_id: UUID, session_id: UUID, key: RequestId, db: Db, actor: Actor
) -> service.SessionView:
    await _staff(db, actor, PermissionCode.ASSISTED_ORDER, store_id)

    async def execute() -> service.SessionView:
        # The same row lock serializes cancellation and order placement.
        session = await service.scoped_session(
            db, actor.user_id, store_id, session_id, require_consent=False
        )
        now = datetime.now(UTC)
        db.add(AssistedSessionCancellation(session_id=session.id, cancelled_at=now))
        service.audit_session(db, session, "session_cancel", key)
        return service.SessionView(id=session.id, expires_at=now, consented_at=session.consented_at)

    return await commit_command(
        db, actor.user_id, key, f"end:{store_id}:{session_id}", carts.Body(),
        service.SessionView, execute,
    )


@router.post("/lookup")
async def lookup(
    store_id: UUID, body: PhoneLookup, request: Request, key: RequestId, db: Db, actor: Actor
) -> service.SessionView:
    await _staff(db, actor, PermissionCode.ASSISTED_CUSTOMER_LOOKUP, store_id)
    if not await is_active_store(db, store_id):
        raise CommandProblem(404, "STORE_NOT_FOUND")
    source = request.client.host if request.client else "unknown"
    error = None
    try:
        allowed = await allow_attempts(
            login_redis,
            "assisted-lookup",
            (
                ("agent", str(actor.user_id), 20),
                ("source", source, 100),
                ("phone", body.phone_e164, 10),
            ),
            300,
        )
        if not allowed:
            error = CommandProblem(429, "ASSISTED_LOOKUP_RATE_LIMIT")
    except RedisError:
        error = CommandProblem(503, "ASSISTED_LOOKUP_UNAVAILABLE")
    if error:
        record_event(
            db,
            action="assisted.lookup",
            outcome="DENIED",
            target_type="store",
            target_id=store_id,
            actor_user_id=actor.user_id,
            store_id=store_id,
            request_id=key,
            facts={"reason": error.code},
        )
        await db.commit()
        raise error
    result = await service.exact_lookup(db, actor.user_id, store_id, body.phone_e164, key)
    await db.commit()
    if result is None:
        raise CommandProblem(404, "ASSISTED_CUSTOMER_NOT_FOUND")
    return result


@router.post("/{session_id}/consent")
async def attest_consent(
    store_id: UUID, session_id: UUID, body: Consent, key: RequestId, db: Db, actor: Actor
) -> service.SessionView:
    await _staff(db, actor, PermissionCode.ASSISTED_ORDER, store_id)

    async def execute() -> service.SessionView:
        session = await service.scoped_session(
            db, actor.user_id, store_id, session_id, require_consent=False
        )
        if session.consented_at is not None:
            raise CommandProblem(409, "ASSISTED_CONSENT_ALREADY_RECORDED")
        session.call_ref = body.call_ref
        session.consented_at = datetime.now(UTC)
        service.audit_session(db, session, "consent_record", key)
        return service.SessionView.model_validate(session)

    return await commit_command(
        db, actor.user_id, key, f"assisted:{session_id}:consent", body, service.SessionView, execute
    )


@router.get("/{session_id}/addresses")
async def addresses(
    store_id: UUID, session_id: UUID, db: Db, actor: Actor
) -> list[service.SavedAddress]:
    await _staff(db, actor, PermissionCode.ASSISTED_ORDER, store_id)
    session = await service.scoped_session(db, actor.user_id, store_id, session_id)
    response = await service.saved_addresses(db, session)
    service.audit_session(db, session, "address_read", uuid4())
    await db.commit()
    return response


@router.post("/{session_id}/address", status_code=201)
async def address(
    store_id: UUID, session_id: UUID, body: carts.CartCreate, key: RequestId, db: Db, actor: Actor
) -> carts.CartReference:
    await _staff(db, actor, PermissionCode.ASSISTED_ORDER, store_id)

    async def execute() -> carts.CartReference:
        session = await service.scoped_session(db, actor.user_id, store_id, session_id)
        return await service.select_address(db, session, body, key)

    return await commit_command(
        db, actor.user_id, key, f"assisted:{session_id}:address", body, carts.CartReference, execute
    )


@router.post("/{session_id}/items/{sku_id}")
async def items(
    store_id: UUID,
    session_id: UUID,
    sku_id: UUID,
    body: LineEdit,
    key: RequestId,
    db: Db,
    actor: Actor,
) -> carts.CartReference:
    await _staff(db, actor, PermissionCode.ASSISTED_ORDER, store_id)

    async def execute() -> carts.CartReference:
        session = await service.scoped_session(db, actor.user_id, store_id, session_id)
        if body.action == "remove" and body.quantity is None:
            edit = carts.EditRevision(expected_revision=body.expected_revision)
        elif body.action != "remove" and body.quantity is not None:
            edit = carts.SetQuantity(
                expected_revision=body.expected_revision, quantity=body.quantity
            )
        else:
            raise CommandProblem(422, "INVALID_ASSISTED_QUANTITY")
        cart = await carts.change_line(
            db,
            session.customer_id,
            service.require_cart(session),
            sku_id,
            body.action,
            edit,
            key,
            channel="PHONE",
        )
        session.quote_id = None
        service.audit_session(db, session, "cart_edit", key)
        return cart

    return await commit_command(
        db,
        actor.user_id,
        key,
        f"assisted:{session_id}:item:{sku_id}",
        body,
        carts.CartReference,
        execute,
    )


@router.post("/{session_id}/quote", status_code=201)
async def quote(
    store_id: UUID, session_id: UUID, body: carts.EditRevision, key: RequestId, db: Db, actor: Actor
) -> quotes.QuoteView:
    await _staff(db, actor, PermissionCode.ASSISTED_ORDER, store_id)

    async def execute() -> quotes.QuoteView:
        session = await service.scoped_session(db, actor.user_id, store_id, session_id)
        quote = await quotes.create_quote(
            db,
            session.customer_id,
            key,
            quotes.QuoteRequest(
                cart_id=service.require_cart(session), expected_revision=body.expected_revision
            ),
            channel="PHONE",
        )
        session.quote_id = quote.id
        service.audit_session(db, session, "quote_readback", key)
        return quote

    return await commit_command(
        db, actor.user_id, key, f"assisted:{session_id}:quote", body, quotes.QuoteView, execute
    )


@router.post("/{session_id}/orders", status_code=201)
async def confirm(
    store_id: UUID,
    session_id: UUID,
    body: service.Confirmation,
    key: RequestId,
    db: Db,
    actor: Actor,
) -> service.AssistedOrderView:
    await _staff(db, actor, PermissionCode.ASSISTED_ORDER, store_id)

    async def execute() -> service.AssistedOrderView:
        session = await service.scoped_session(db, actor.user_id, store_id, session_id)
        return await service.place_assisted_order(db, session, body, key)

    return await commit_command(
        db,
        actor.user_id,
        key,
        f"assisted:{session_id}:order",
        body,
        service.AssistedOrderView,
        execute,
    )


@router.get("/sessions/{session_id}/order")
async def manage_order(
    store_id: UUID, session_id: UUID, db: Db, actor: Actor
) -> manage.ManageOrder:
    await _staff(db, actor, PermissionCode.ASSISTED_ORDER, store_id)
    return await manage.detail(db, actor.user_id, store_id, session_id)


@router.post("/sessions/{session_id}/order/revise")
async def revise_order(
    store_id: UUID,
    session_id: UUID,
    body: manage.ManageAction,
    key: RequestId,
    db: Db,
    actor: Actor,
) -> manage.RevisionResult:
    await _staff(db, actor, PermissionCode.ASSISTED_ORDER, store_id)
    return await commit_command(
        db,
        actor.user_id,
        key,
        f"assisted:{session_id}:revise",
        body,
        manage.RevisionResult,
        lambda: manage.revise(db, actor.user_id, store_id, session_id, body, key),
    )


@router.post("/sessions/{session_id}/order/cancel")
async def cancel_placed_order(
    store_id: UUID,
    session_id: UUID,
    body: manage.ManageAction,
    key: RequestId,
    db: Db,
    actor: Actor,
) -> service.OrderRef:
    await _staff(db, actor, PermissionCode.ASSISTED_ORDER, store_id)
    return await commit_command(
        db,
        actor.user_id,
        key,
        f"assisted:{session_id}:cancel",
        body,
        service.OrderRef,
        lambda: manage.cancel(db, actor.user_id, store_id, session_id, body, key),
    )


@router.post("/sessions/{session_id}/order/resend")
async def resend_order_link(
    store_id: UUID,
    session_id: UUID,
    body: manage.ManageAction,
    key: RequestId,
    db: Db,
    actor: Actor,
) -> service.OrderRef:
    await _staff(db, actor, PermissionCode.ASSISTED_ORDER, store_id)
    return await commit_command(
        db,
        actor.user_id,
        key,
        f"assisted:{session_id}:resend",
        body,
        service.OrderRef,
        lambda: manage.resend(db, actor.user_id, store_id, session_id, body, key),
    )
