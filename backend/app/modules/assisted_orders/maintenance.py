from datetime import UTC, datetime, timedelta
from typing import Protocol
from uuid import UUID

from sqlalchemy import or_, select, update
from sqlalchemy.ext.asyncio import AsyncSession

from app.core.problems import CommandProblem
from app.modules.assisted_orders.models import AssistedPaymentMessage, DoorCollection
from app.modules.audit.service import record_event
from app.modules.identity.customer_models import CustomerProfile
from app.modules.identity.models import User
from app.modules.orders.lifecycle import _exception, lock_order
from app.modules.orders.models import Order
from app.modules.payments.providers import HostedPaymentProvider
from app.modules.payments.service import create_hosted_attempt

SEND_LEASE = timedelta(minutes=1)


class PaymentLinkSender(Protocol):
    async def submit(self, phone: str, hosted_url: str, message_id: UUID) -> None: ...


class LocalPaymentLinkSender:
    async def submit(self, phone: str, hosted_url: str, message_id: UUID) -> None:
        """Acknowledge a local test message without network access."""


async def maintain_assisted_due(session_factory, at: datetime, key: UUID) -> None:
    async with session_factory.begin() as db:
        await db.execute(
            update(AssistedPaymentMessage)
            .where(
                AssistedPaymentMessage.state == "QUEUED", AssistedPaymentMessage.expires_at <= at
            )
            .values(state="EXPIRED")
        )
        overdue = list(
            await db.execute(
                select(DoorCollection.order_id, Order.store_id)
                .join(Order, Order.id == DoorCollection.order_id)
                .where(
                    DoorCollection.state == "COLLECTION_DUE",
                    DoorCollection.due_at <= at,
                    Order.status.in_(("DELIVERED", "DELIVERY_FAILED")),
                )
                .order_by(DoorCollection.order_id)
            )
        )
    for order_id, store_id in overdue:
        async with session_factory.begin() as db:
            order = await lock_order(db, order_id, store_id)
            collection = await db.get(DoorCollection, order_id)
            from app.modules.delivery_capacity.allocations import assigned_window

            window = await assigned_window(db, order_id)
            due = window.ends_at if window else collection.due_at
            if (
                collection.state == "COLLECTION_DUE"
                and due <= at
                and order.status in {"DELIVERED", "DELIVERY_FAILED"}
            ):
                await _exception(db, order, "PAY_AT_DOOR_COLLECTION_OVERDUE", order_id, key)


async def deliver_payment_links(
    session_factory, provider: HostedPaymentProvider, sender: PaymentLinkSender
) -> int:
    ready_at = datetime.now(UTC)
    async with session_factory.begin() as db:
        order_ids = list(
            await db.scalars(
                select(AssistedPaymentMessage.order_id)
                .where(
                    AssistedPaymentMessage.state == "QUEUED",
                    AssistedPaymentMessage.expires_at > ready_at,
                    or_(
                        AssistedPaymentMessage.claimed_at.is_(None),
                        AssistedPaymentMessage.claimed_at <= ready_at - SEND_LEASE,
                    ),
                )
                .order_by(AssistedPaymentMessage.created_at, AssistedPaymentMessage.order_id)
                .limit(25)
            )
        )
    sent = 0
    for order_id in order_ids:
        sent += await _deliver_one(session_factory, provider, sender, order_id)
    return sent


async def _deliver_one(
    session_factory, provider: HostedPaymentProvider, sender: PaymentLinkSender, order_id: UUID
) -> bool:
    at = datetime.now(UTC)
    async with session_factory.begin() as db:
        message = await db.get(
            AssistedPaymentMessage, order_id, with_for_update={"skip_locked": True}
        )
        if message is None or message.state != "QUEUED" or message.expires_at <= at:
            return False
        if message.claimed_at is not None and message.claimed_at > at - SEND_LEASE:
            return False
        message.claimed_at = at
        order = await db.get(Order, order_id)
        owner = order.customer_id
        message_id = message.session_id
    try:
        async with session_factory() as db:
            attempt = await create_hosted_attempt(db, provider, owner, order_id, message_id)
            attempt_id, hosted_url = attempt.id, attempt.hosted_url
    except CommandProblem as error:
        if error.code == "ORDER_NOT_PAYABLE":
            async with session_factory.begin() as db:
                message = await _claimed_message(db, order_id, at)
                if message:
                    message.state = "EXPIRED"
        return False
    async with session_factory.begin() as db:
        message = await _claimed_message(db, order_id, at)
        if message is None:
            return False
        phone = await db.scalar(
            select(CustomerProfile.phone_e164)
            .join(User, User.id == CustomerProfile.user_id)
            .where(CustomerProfile.user_id == owner, User.status == "ACTIVE")
        )
        if phone is None:
            message.state = "REVIEW"
            return False
        message.attempt_id = attempt_id
    try:
        await sender.submit(phone, hosted_url, message_id)
    except CommandProblem as error:
        if error.code not in {
            "SMS_RATE_LIMITED",
            "SMS_CONNECTION_FAILED",
            "LOCAL_NOTIFICATION_FAILURE",
        }:
            async with session_factory.begin() as db:
                message = await _claimed_message(db, order_id, at)
                if message:
                    message.state = "REVIEW"
        return False
    async with session_factory.begin() as db:
        message = await _claimed_message(db, order_id, at)
        if message is None:
            return False
        message.state = "SENT"
        message.sent_at = datetime.now(UTC)
        order = await db.get(Order, order_id)
        record_event(
            db,
            action="assisted.payment_link.submit",
            outcome="SUCCESS",
            target_type="order",
            target_id=order_id,
            store_id=order.store_id,
            request_id=message_id,
        )
    return True


async def _claimed_message(
    db: AsyncSession, order_id: UUID, claim_at: datetime
) -> AssistedPaymentMessage | None:
    message = await db.get(AssistedPaymentMessage, order_id, with_for_update=True)
    if message.state == "QUEUED" and message.claimed_at == claim_at:
        return message
    return None
