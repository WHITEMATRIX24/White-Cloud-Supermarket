from datetime import UTC, datetime, timedelta
from uuid import UUID, uuid4

from pydantic import BaseModel, ConfigDict
from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession

from app.core.problems import CommandProblem
from app.modules.assisted_orders.models import DoorCollection
from app.modules.delivery.proof import CollectionView, in_delivery, record_collection
from app.modules.delivery.proof_models import DoorPayment, DoorUpiSession
from app.modules.identity.authorization import ActorContext, PermissionCode
from app.modules.orders.adjustments import adjusted_payable
from app.modules.orders.lifecycle import _exception, lock_order
from app.modules.payments.providers import DynamicUpiProvider, configured_provider
from app.modules.payments.razorpay import RazorpayTestProvider


class UpiView(BaseModel):
    model_config = ConfigDict(from_attributes=True)
    id: UUID
    image_url: str
    expires_at: datetime
    amount_paise: int


def get_dynamic_upi_provider() -> DynamicUpiProvider | None:
    try:
        provider = configured_provider()
    except CommandProblem:
        return None
    return provider if isinstance(provider, RazorpayTestProvider) else None


async def start_upi(
    db: AsyncSession, store: UUID, task_id: UUID, actor: ActorContext, provider: DynamicUpiProvider
) -> UpiView:
    _, attempt, order = await in_delivery(
        db, store, task_id, actor, PermissionCode.DELIVERY_COLLECT
    )
    collection = await db.get(DoorCollection, order.id)
    if collection is None or collection.state not in {"COLLECTION_DUE", "COLLECTION_FAILED"}:
        raise CommandProblem(409, "DELIVERY_COLLECTION_NOT_DUE")
    existing = await db.scalar(select(DoorUpiSession).where(DoorUpiSession.order_id == order.id))
    now = datetime.now(UTC)
    if existing:
        if (
            existing.state == "OPEN"
            and existing.attempt_id == attempt.id
            and existing.expires_at > now
        ):
            return UpiView.model_validate(existing)
        raise CommandProblem(409, "DELIVERY_UPI_RECONCILIATION_REQUIRED")
    identifier, order_id, expiry = (
        uuid4(),
        order.id,
        (now + timedelta(minutes=5)).replace(microsecond=0),
    )
    amount = await adjusted_payable(db, order)
    session = DoorUpiSession(
        id=identifier,
        order_id=order_id,
        attempt_id=attempt.id,
        amount_paise=amount,
        expires_at=expiry,
    )
    db.add(session)
    await db.commit()
    try:
        hosted = await provider.create_fixed_qr(identifier, amount, expiry)
    except CommandProblem as error:
        order = await lock_order(db, order_id, store)
        session = await db.get(DoorUpiSession, identifier)
        session.state = "REVIEW"
        await _exception(db, order, "DELIVERY_UPI_RECONCILIATION_REQUIRED", session.id, identifier)
        await db.commit()
        raise error
    await lock_order(db, order_id, store)
    session = await db.get(DoorUpiSession, identifier)
    session.qr_id = hosted.remote_id
    session.image_url = hosted.image_url
    session.expires_at = hosted.expires_at
    session.state = "OPEN"
    response = UpiView.model_validate(session)
    await db.commit()
    return response


async def verify_upi(
    db: AsyncSession,
    store: UUID,
    task_id: UUID,
    actor: ActorContext,
    key: UUID,
    session_id: UUID,
    provider: DynamicUpiProvider,
) -> CollectionView:
    _, attempt, order = await in_delivery(
        db, store, task_id, actor, PermissionCode.DELIVERY_COLLECT
    )
    session = await db.get(DoorUpiSession, session_id)
    if session is None or session.order_id != order.id or session.attempt_id != attempt.id:
        raise CommandProblem(404, "DELIVERY_UPI_SESSION_NOT_FOUND")
    if session.state == "PAID":
        payment = await db.get(DoorPayment, order.id)
        return CollectionView(order_id=order.id, amount_paise=payment.amount_paise, method="UPI")
    if session.state != "OPEN" or not session.qr_id:
        raise CommandProblem(409, "DELIVERY_UPI_RECONCILIATION_REQUIRED")
    remote = session.qr_id
    await db.commit()
    payment = await provider.lookup_qr_capture(remote)
    if payment is None:
        raise CommandProblem(409, "DELIVERY_UPI_PAYMENT_PENDING")
    _, attempt, order = await in_delivery(
        db, store, task_id, actor, PermissionCode.DELIVERY_COLLECT
    )
    session = await db.get(DoorUpiSession, session_id, populate_existing=True)
    if session.attempt_id != attempt.id:
        raise CommandProblem(409, "DELIVERY_UPI_RECONCILIATION_REQUIRED")
    if session.state == "PAID":
        recorded = await db.get(DoorPayment, order.id)
        return CollectionView(order_id=order.id, amount_paise=recorded.amount_paise, method="UPI")
    if (payment.qr_id, payment.amount_paise) != (session.qr_id, session.amount_paise):
        await _exception(db, order, "DELIVERY_UPI_CAPTURE_MISMATCH", session.id, key)
        await db.commit()
        raise CommandProblem(409, "DELIVERY_UPI_CAPTURE_MISMATCH")
    result = await record_collection(
        db,
        order,
        attempt,
        actor.user_id,
        key,
        payment.amount_paise,
        provider_reference=payment.payment_id,
    )
    session.state = "PAID"
    await db.commit()
    return result
