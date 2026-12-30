from datetime import UTC, datetime
from typing import Literal
from uuid import UUID, uuid4

from pydantic import BaseModel, ConfigDict, Field
from sqlalchemy import func, select, tuple_
from sqlalchemy.ext.asyncio import AsyncSession

from app.core.config import settings
from app.core.problems import CommandProblem
from app.modules.audit.service import record_event
from app.modules.customer_support.models import (
    CaseEvent,
    CaseMessage,
    CustomerReturn,
    OfflineRefund,
    SupportCase,
    SupportDecision,
)
from app.modules.delivery.proof_models import DoorPayment
from app.modules.notifications.events import enqueue
from app.modules.orders.carts import Body, EditRevision
from app.modules.orders.lifecycle import lock_order, owner_order
from app.modules.orders.models import Order, OrderItem
from app.modules.payments.models import PaymentCapture, RefundRequest
from app.modules.payments.refunds import request_refund


class RequestedItem(Body):
    sku_id: UUID
    quantity: int = Field(strict=True, gt=0, le=99)


class CaseInput(Body):
    category: Literal[
        "MISSING_PRODUCT",
        "INCORRECT_PRODUCT",
        "DAMAGED_GOODS",
        "PAYMENT",
        "DELIVERY",
        "CANCELLATION",
        "REFUND",
        "RETURN",
    ]
    order_item_id: UUID | None = None
    return_items: list[RequestedItem] = Field(default_factory=list, max_length=50)
    message: str = Field(min_length=3, max_length=2000)


class MessageInput(Body):
    message: str = Field(min_length=3, max_length=2000)


class StaffMessageInput(MessageInput):
    internal: bool = Field(default=False, strict=True)


class Transition(EditRevision):
    state: Literal["UNDER_REVIEW", "WAITING_CUSTOMER", "ESCALATED", "RESOLVED", "CLOSED"]
    reason: str = Field(min_length=4, max_length=120)


class Remedy(EditRevision):
    amount_paise: int = Field(strict=True, gt=0, le=10**12)
    reason: str = Field(min_length=4, max_length=500)


class PayoutEvidence(EditRevision):
    payout_reference: str = Field(pattern=r"^[A-Za-z0-9_-]{8,96}$")


class CaseView(BaseModel):
    model_config = ConfigDict(from_attributes=True)
    id: UUID
    order_id: UUID
    order_item_id: UUID | None
    category: str
    state: str
    revision: int


class MessageView(BaseModel):
    model_config = ConfigDict(from_attributes=True)
    id: UUID
    visibility: str
    message: str
    created_at: datetime
    sender: Literal["CUSTOMER", "SUPPORT"] | None = None


class CaseDetail(CaseView):
    messages: list[MessageView]
    order_reference: str | None = None
    order_status: str | None = None
    order_total_paise: int | None = None
    return_status: str | None = None
    return_refund_cap_paise: int | None = None
    refund_status: str | None = None
    refund_amount_paise: int | None = None
    offline_refund_id: UUID | None = None
    credit_note_number: str | None = None


class StaffCaseDetail(CaseDetail):
    payout_reference: str | None = None
    payout_recorded_at: datetime | None = None
    payout_same_operator: bool | None = None
    payout_requires_other_operator: bool = False


class DecisionView(BaseModel):
    case_id: UUID
    reference: UUID
    mode: Literal["GATEWAY", "OFFLINE"]


async def open_case(
    db: AsyncSession,
    customer: UUID,
    order_id: UUID,
    key: UUID,
    body: CaseInput,
    *,
    staff_actor: UUID | None = None,
) -> CaseView:
    order = await owner_order(db, customer, order_id)
    if body.order_item_id and not await db.scalar(
        select(OrderItem.id).where(
            OrderItem.id == body.order_item_id, OrderItem.order_id == order.id
        )
    ):
        raise CommandProblem(404, "SUPPORT_ORDER_ITEM_NOT_FOUND")
    requested = {}
    if body.return_items:
        if body.category != "RETURN" or order.status != "DELIVERED" or body.order_item_id:
            raise CommandProblem(409, "RETURN_SELECTION_NOT_AVAILABLE")
        items = {
            item.sku_id: item
            for item in await db.scalars(select(OrderItem).where(OrderItem.order_id == order.id))
        }
        for line in body.return_items:
            item = items.get(line.sku_id)
            if (
                item is None
                or str(line.sku_id) in requested
                or line.quantity > item.fulfilled_quantity
            ):
                raise CommandProblem(409, "RETURN_QUANTITY_EXCEEDS_DELIVERED")
            requested[str(line.sku_id)] = line.quantity
    row = SupportCase(
        id=uuid4(),
        order_id=order.id,
        store_id=order.store_id,
        customer_id=customer,
        order_item_id=body.order_item_id,
        category=body.category,
        requested_items=requested or None,
    )
    db.add(row)
    await db.flush()
    author = staff_actor or customer
    db.add(
        CaseMessage(case_id=row.id, author_id=author, visibility="CUSTOMER", message=body.message)
    )
    _record(db, row, order, None, author, key, "CASE_OPENED")
    return CaseView.model_validate(row)


async def scoped_case(
    db: AsyncSession,
    case_id: UUID,
    *,
    customer: UUID | None = None,
    store: UUID | None = None,
    lock: bool = False,
) -> SupportCase:
    query = select(SupportCase).where(SupportCase.id == case_id)
    if customer is not None:
        query = query.where(SupportCase.customer_id == customer)
    if store is not None:
        query = query.where(SupportCase.store_id == store)
    row = await db.scalar(
        query.with_for_update().execution_options(populate_existing=True) if lock else query
    )
    if row is None:
        raise CommandProblem(404, "SUPPORT_CASE_NOT_FOUND")
    return row


async def detail(
    db: AsyncSession,
    row: SupportCase,
    *,
    staff_actor: UUID | None = None,
    super_admin: bool = False,
) -> CaseDetail:
    query = select(CaseMessage).where(CaseMessage.case_id == row.id)
    if staff_actor is None:
        query = query.where(CaseMessage.visibility == "CUSTOMER")
    messages = list(
        await db.scalars(
            query.order_by(CaseMessage.created_at.desc(), CaseMessage.id.desc()).limit(100)
        )
    )
    order = await db.get(Order, row.order_id)
    returned = await db.get(CustomerReturn, row.id)
    refund = await db.scalar(
        select(RefundRequest)
        .join(SupportDecision, SupportDecision.refund_id == RefundRequest.id)
        .where(SupportDecision.case_id == row.id)
        .order_by(RefundRequest.created_at.desc())
        .limit(1)
    )
    offline = await db.scalar(
        select(OfflineRefund)
        .where(OfflineRefund.case_id == row.id)
        .order_by(OfflineRefund.requested_at.desc())
        .limit(1)
    )
    from app.modules.invoicing.models import CreditNote

    credit = (
        await db.scalar(
            select(CreditNote.number).where(
                CreditNote.refund_id == refund.id
                if refund
                else CreditNote.offline_refund_id == offline.id
            )
        )
        if refund or offline
        else None
    )
    detail = CaseDetail(
        **CaseView.model_validate(row).model_dump(),
        messages=[
            MessageView.model_validate(message).model_copy(
                update={"sender": "CUSTOMER" if message.author_id == row.customer_id else "SUPPORT"}
            )
            for message in reversed(messages)
        ],
        order_reference=order.public_ref,
        order_status=order.status,
        order_total_paise=order.payable_paise,
        return_status=returned.state if returned else None,
        return_refund_cap_paise=returned.refund_cap_paise if returned else None,
        refund_status=refund.state
        if refund
        else ("SETTLED" if offline.confirmed_at else "PAYOUT_REQUIRED")
        if offline
        else None,
        refund_amount_paise=refund.amount_paise
        if refund
        else offline.amount_paise
        if offline
        else None,
        offline_refund_id=offline.id if staff_actor and offline else None,
        credit_note_number=credit,
    )
    if staff_actor is None:
        return detail
    return StaffCaseDetail(
        **detail.model_dump(),
        payout_reference=offline.payout_ref if offline else None,
        payout_recorded_at=offline.confirmed_at if offline else None,
        payout_same_operator=(
            offline.requested_by == offline.confirmed_by
            if offline and offline.confirmed_at else None
        ),
        payout_requires_other_operator=bool(
            offline and not offline.confirmed_at
            and _needs_other_operator(offline, staff_actor, super_admin)
        ),
    )


async def message(
    db: AsyncSession, row: SupportCase, actor: UUID, key: UUID, text: str, *, internal: bool = False
) -> MessageView:
    if row.state in {"CLOSED", "RESOLVED"}:
        raise CommandProblem(409, "SUPPORT_CASE_CLOSED")
    entry = CaseMessage(
        case_id=row.id,
        author_id=actor,
        visibility="INTERNAL" if internal else "CUSTOMER",
        message=text,
    )
    db.add(entry)
    order = await db.get(Order, row.order_id)
    previous = row.state
    if actor == row.customer_id and row.state == "WAITING_CUSTOMER":
        row.state = "UNDER_REVIEW"
    row.revision += 1
    _record(
        db,
        row,
        order,
        previous,
        actor,
        key,
        "CASE_MESSAGE_ADDED",
        notify=not internal and actor != row.customer_id,
    )
    await db.flush()
    return MessageView.model_validate(entry).model_copy(
        update={"sender": "CUSTOMER" if actor == row.customer_id else "SUPPORT"}
    )


def require_revision(row: SupportCase, expected: int) -> None:
    if row.revision != expected:
        raise CommandProblem(409, "SUPPORT_CASE_REVISION_CONFLICT")


async def transition(
    db: AsyncSession,
    row: SupportCase,
    actor: UUID,
    key: UUID,
    body: Transition,
    *,
    admin: bool,
) -> CaseView:
    require_revision(row, body.expected_revision)
    allowed = {
        "OPEN": {"UNDER_REVIEW", "ESCALATED"},
        "UNDER_REVIEW": {"WAITING_CUSTOMER", "ESCALATED", "RESOLVED"},
        "WAITING_CUSTOMER": {"UNDER_REVIEW", "ESCALATED"},
        "RESOLUTION_PROPOSED": {"RESOLVED", "ESCALATED"},
        "ESCALATED": {"UNDER_REVIEW", "RESOLVED"} if admin else set(),
        "RESOLVED": {"CLOSED"},
    }
    if body.state not in allowed.get(row.state, set()):
        raise CommandProblem(409, "SUPPORT_TRANSITION_NOT_ALLOWED")
    if row.handler_id not in {None, actor} and not admin:
        raise CommandProblem(403, "SUPPORT_HANDLER_SCOPE_DENIED")
    if body.state == "RESOLVED":
        returned = await db.get(CustomerReturn, row.id)
        if returned and returned.state not in {"REVIEWED", "CANCELLED"}:
            raise CommandProblem(409, "RETURN_REVIEW_REQUIRED")
        await _require_settled_remedies(db, row.id)
        if returned and returned.state == "REVIEWED":
            from app.modules.customer_support.return_credit import ensure_credit

            await ensure_credit(db, row, actor, key)
        db.add(
            SupportDecision(
                case_id=row.id,
                actor_id=actor,
                kind="EXPLANATION",
                reason=body.reason,
                request_id=key,
            )
        )
    previous = row.state
    row.handler_id = actor
    row.state = body.state
    row.revision += 1
    order = await db.get(Order, row.order_id)
    _record(db, row, order, previous, actor, key, body.reason)
    return CaseView.model_validate(row)


async def _require_settled_remedies(db: AsyncSession, case_id: UUID) -> None:
    hanging = await db.scalar(
        select(SupportDecision.id)
        .join(RefundRequest, RefundRequest.id == SupportDecision.refund_id)
        .where(SupportDecision.case_id == case_id, RefundRequest.state != "SETTLED")
        .limit(1)
    )
    offline = await db.scalar(
        select(OfflineRefund.id)
        .where(OfflineRefund.case_id == case_id, OfflineRefund.confirmed_at.is_(None))
        .limit(1)
    )
    if hanging or offline:
        raise CommandProblem(409, "SUPPORT_REMEDY_NOT_SETTLED")


async def approve_remedy(
    db: AsyncSession,
    store: UUID,
    case_id: UUID,
    actor: UUID,
    key: UUID,
    body: Remedy,
    *,
    admin: bool,
) -> DecisionView:
    scoped = await scoped_case(db, case_id, store=store)
    order = await lock_order(db, scoped.order_id, store)
    row = await scoped_case(db, case_id, store=store, lock=True)
    require_revision(row, body.expected_revision)
    if row.state != "UNDER_REVIEW" and not (admin and row.state == "ESCALATED"):
        raise CommandProblem(409, "SUPPORT_CASE_NOT_UNDER_REVIEW")
    if row.handler_id not in {None, actor} and not admin:
        raise CommandProblem(403, "SUPPORT_HANDLER_SCOPE_DENIED")
    if row.category == "RETURN" and order.status == "DELIVERED":
        returned = await db.get(CustomerReturn, row.id)
        if returned is None or returned.state != "REVIEWED":
            raise CommandProblem(409, "RETURN_REVIEW_REQUIRED")
        if body.amount_paise > returned.refund_cap_paise:
            raise CommandProblem(409, "REFUND_EXCEEDS_RETURN_VALUE")
        if await db.scalar(
            select(SupportDecision.id)
            .where(
                SupportDecision.case_id == row.id,
                SupportDecision.kind.in_(("REFUND", "OFFLINE_REFUND")),
            )
            .limit(1)
        ):
            raise CommandProblem(409, "RETURN_REFUND_ALREADY_APPROVED")
    cap = None if admin else settings.payment_manager_refund_limit_paise
    if cap is not None and body.amount_paise > cap:
        raise CommandProblem(403, "REFUND_REQUIRES_SUPER_ADMIN")
    capture = await db.scalar(
        select(PaymentCapture).where(
            PaymentCapture.order_id == order.id, PaymentCapture.outcome == "CONFIRMED"
        )
    )
    if capture:
        allocation = {row.order_item_id: body.amount_paise} if row.order_item_id else {}
        refund = await request_refund(
            db,
            store,
            capture.id,
            body.amount_paise,
            "SUPPORT_APPROVED",
            key,
            actor,
            items=allocation,
            authority_limit=cap,
        )
        reference, gateway, kind, mode = refund.id, refund.id, "REFUND", "GATEWAY"
    else:
        paid = await db.get(DoorPayment, order.id)
        reserved = await db.scalar(
            select(func.coalesce(func.sum(OfflineRefund.amount_paise), 0)).where(
                OfflineRefund.order_id == order.id
            )
        )
        if paid is None or reserved + body.amount_paise > paid.amount_paise:
            raise CommandProblem(409, "OFFLINE_REFUND_EXCEEDS_COLLECTION")
        if cap is not None and reserved + body.amount_paise > cap:
            raise CommandProblem(403, "REFUND_REQUIRES_SUPER_ADMIN")
        reference, gateway, kind, mode = uuid4(), None, "OFFLINE_REFUND", "OFFLINE"
        db.add(
            OfflineRefund(
                id=reference,
                order_id=order.id,
                case_id=row.id,
                requested_by=actor,
                amount_paise=body.amount_paise,
            )
        )
    db.add(
        SupportDecision(
            case_id=row.id,
            actor_id=actor,
            kind=kind,
            refund_id=gateway,
            reason=body.reason,
            request_id=key,
        )
    )
    previous = row.state
    row.handler_id = actor
    row.state = "RESOLUTION_PROPOSED"
    row.revision += 1
    _record(db, row, order, previous, actor, key, "REFUND_APPROVED")
    return DecisionView(case_id=row.id, reference=reference, mode=mode)


def _needs_other_operator(payout: OfflineRefund, actor: UUID, super_admin: bool) -> bool:
    return (
        not super_admin and payout.requested_by == actor
        and payout.amount_paise > settings.payment_manager_refund_limit_paise
    )


async def confirm_payout(
    db: AsyncSession,
    store: UUID,
    case_id: UUID,
    refund_id: UUID,
    actor: UUID,
    key: UUID,
    body: PayoutEvidence,
    *,
    super_admin: bool = False,
) -> DecisionView:
    scoped = await scoped_case(db, case_id, store=store)
    order = await lock_order(db, scoped.order_id, store)
    row = await scoped_case(db, case_id, store=store, lock=True)
    require_revision(row, body.expected_revision)
    payout = await db.get(OfflineRefund, refund_id, with_for_update=True)
    if payout is None or payout.case_id != row.id:
        raise CommandProblem(404, "OFFLINE_REFUND_NOT_FOUND")
    if payout.confirmed_at:
        raise CommandProblem(409, "OFFLINE_REFUND_ALREADY_SETTLED")
    if _needs_other_operator(payout, actor, super_admin):
        raise CommandProblem(403, "OFFLINE_REFUND_REQUIRES_SEPARATE_REVIEW")
    if await db.scalar(
        select(OfflineRefund.id).where(OfflineRefund.payout_ref == body.payout_reference)
    ):
        raise CommandProblem(409, "PAYOUT_REFERENCE_ALREADY_USED")
    payout.confirmed_at = datetime.now(UTC)
    payout.confirmed_by = actor
    payout.payout_ref = body.payout_reference
    row.revision += 1
    _record(db, row, order, row.state, actor, key, "OFFLINE_PAYOUT_RECORDED")
    return DecisionView(case_id=row.id, reference=payout.id, mode="OFFLINE")


def support_update(previous: str | None, state: str, reason: str) -> str:
    if previous is None:
        return "SUPPORT_OPENED"
    if previous == state or reason in {"CUSTOMER_RETURN_APPROVED", "CUSTOMER_RETURN_REVIEWED"}:
        return {
            "CASE_MESSAGE_ADDED": "SUPPORT_REPLY",
            "OFFLINE_PAYOUT_RECORDED": "SUPPORT_PAYOUT_RECORDED",
            "CUSTOMER_RETURN_APPROVED": "SUPPORT_RETURN_APPROVED",
            "CUSTOMER_RETURN_COLLECTED": "SUPPORT_RETURN_COLLECTED",
            "CUSTOMER_RETURN_RECEIVED": "SUPPORT_RETURN_RECEIVED",
            "CUSTOMER_RETURN_REVIEWED": "SUPPORT_RETURN_REVIEWED",
            "CUSTOMER_RETURN_CANCELLED": "SUPPORT_RETURN_CANCELLED",
        }.get(reason, "SUPPORT_CASE_UPDATED")
    return {
        "UNDER_REVIEW": "SUPPORT_REVIEW",
        "WAITING_CUSTOMER": "SUPPORT_REPLY_NEEDED",
        "ESCALATED": "SUPPORT_ESCALATED",
        "RESOLUTION_PROPOSED": "SUPPORT_REFUND_APPROVED",
        "RESOLVED": "SUPPORT_RESOLVED",
        "CLOSED": "SUPPORT_CLOSED",
    }.get(state, "SUPPORT_CASE_UPDATED")


async def historical_updates(db: AsyncSession, customer: UUID, keys: set[tuple[UUID, datetime]]):
    """Legacy notices share the case event's PostgreSQL transaction timestamp."""
    if not keys:
        return {}
    rows = await db.execute(
        select(
            CaseEvent.case_id, CaseEvent.created_at, CaseEvent.from_state, CaseEvent.to_state,
            CaseEvent.reason,
        )
        .join(SupportCase, SupportCase.id == CaseEvent.case_id)
        .where(
            SupportCase.customer_id == customer,
            tuple_(CaseEvent.case_id, CaseEvent.created_at).in_(keys),
        )
    )
    updates = {}
    for case_id, at, previous, state, reason in rows:
        key = (case_id, at)
        if key in updates:
            updates[key] = "SUPPORT_CASE_UPDATED"
        else:
            updates[key] = support_update(previous, state, reason)
    return updates


def _record(
    db: AsyncSession,
    row: SupportCase,
    order: Order,
    previous: str | None,
    actor: UUID,
    key: UUID,
    reason: str,
    *,
    notify: bool = True,
) -> None:
    db.add(
        CaseEvent(
            case_id=row.id,
            actor_id=actor,
            from_state=previous,
            to_state=row.state,
            reason=reason,
            request_id=key,
        )
    )
    record_event(
        db,
        action="support.case.change",
        outcome="SUCCESS",
        target_type="support_case",
        target_id=row.id,
        actor_user_id=actor,
        store_id=row.store_id,
        request_id=key,
        facts={"state": row.state},
    )
    if notify:
        enqueue(
            db,
            aggregate_type="support_case",
            aggregate_id=row.id,
            version=row.revision,
            event_type="SUPPORT_CASE_UPDATED",
            support_update=support_update(previous, row.state, reason),
            customer=row.customer_id,
            store=row.store_id,
            public_ref=order.public_ref,
        )
