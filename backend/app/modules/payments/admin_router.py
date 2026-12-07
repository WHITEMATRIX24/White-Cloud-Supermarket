from datetime import UTC, datetime
from typing import Annotated, Literal
from uuid import UUID

from fastapi import APIRouter, Depends
from pydantic import BaseModel, ConfigDict, StringConstraints
from sqlalchemy import exists, func, select

from app.core.idempotency import commit_command
from app.core.problems import CommandProblem
from app.modules.audit.service import record_event
from app.modules.catalogue.router import WRITE_ERRORS, Actor, Db, RequestId, WorkflowRoute
from app.modules.identity.address_router import private_address_response
from app.modules.identity.authorization import PermissionCode
from app.modules.orders.carts import Body
from app.modules.orders.models import Order
from app.modules.orders.router import Limit, _staff
from app.modules.payments.models import (
    PaymentAttempt,
    PaymentCapture,
    PaymentEvent,
    PaymentReconciliation,
    RefundAttempt,
    RefundRequest,
)
from app.modules.payments.providers import configured_provider
from app.modules.payments.reconciliation import CHECK_INTERVAL, provider_notices
from app.modules.payments.service import record_notice

router = APIRouter(
    prefix="/manager/stores/{store_id}/payment-reconciliation",
    route_class=WorkflowRoute,
    tags=["payment reconciliation"],
    responses=WRITE_ERRORS,
    dependencies=[Depends(private_address_response)],
)


class AttemptEntry(BaseModel):
    model_config = ConfigDict(from_attributes=True)
    id: UUID
    order_id: UUID
    provider: str
    remote_link_id: str | None
    state: str
    expires_at: datetime
    created_at: datetime
    checked_at: datetime | None


class RefundEntry(BaseModel):
    model_config = ConfigDict(from_attributes=True)
    id: UUID
    capture_id: UUID
    amount_paise: int
    state: str
    reason: str
    created_at: datetime


class AttemptPage[T](BaseModel):
    items: list[T]
    next_after: UUID | None


class RefundProcessing(BaseModel):
    model_config = ConfigDict(from_attributes=True)
    provider: str
    remote_refund_id: str | None
    tries: int
    last_tried_at: datetime
    provider_status: str | None
    last_error: str | None


class RefundDetails(RefundEntry):
    processing: RefundProcessing | None


class CaptureDetails(BaseModel):
    id: UUID
    remote_payment_id: str
    currency: str
    outcome: str
    captured_paise: int
    refunded_paise: int
    pending_paise: int
    under_review_paise: int
    refundable_paise: int
    recorded_at: datetime
    refunds: list[RefundDetails]


class ReconciliationCheck(BaseModel):
    model_config = ConfigDict(from_attributes=True)
    id: UUID
    outcome: str
    capture_count: int
    checked_at: datetime


class ProviderEvent(BaseModel):
    model_config = ConfigDict(from_attributes=True)
    event_type: str
    outcome: str
    capture_id: UUID | None
    received_at: datetime


class AttemptDetails(AttemptEntry):
    captures: list[CaptureDetails]
    observations: list[ProviderEvent]
    reconciliation: list[ReconciliationCheck]


class CheckRequest(Body):
    reason: Annotated[str, StringConstraints(strip_whitespace=True, min_length=3, max_length=160)]


async def _attempt(db: Db, store: UUID, attempt_id: UUID) -> PaymentAttempt:
    attempt = await db.scalar(
        select(PaymentAttempt)
        .join(Order, Order.id == PaymentAttempt.order_id)
        .where(PaymentAttempt.id == attempt_id, Order.store_id == store)
    )
    if attempt is None:
        raise CommandProblem(404, "PAYMENT_ATTEMPT_NOT_FOUND")
    return attempt


def _page(rows, limit, schema):
    return AttemptPage(
        items=[schema.model_validate(row) for row in rows[:limit]],
        next_after=rows[limit - 1].id if len(rows) > limit else None,
    )


@router.get("/attempts")
async def attempts(
    store_id: UUID,
    db: Db,
    actor: Actor,
    after: UUID | None = None,
    limit: Limit = 25,
    state: Literal["CREATING", "OPEN", "FAILED", "EXPIRED", "CAPTURED"] | None = None,
    order_id: UUID | None = None,
    reconciliation: Literal["UNCHECKED", "CHECKED", "EXCEPTION"] | None = None,
    since: datetime | None = None,
) -> AttemptPage[AttemptEntry]:
    await _staff(db, actor, PermissionCode.REFUND_DECIDE, store_id)
    query = (
        select(PaymentAttempt)
        .join(Order, Order.id == PaymentAttempt.order_id)
        .where(Order.store_id == store_id)
    )
    if after:
        query = query.where(PaymentAttempt.id > after)
    if state:
        query = query.where(PaymentAttempt.state == state)
    if order_id:
        query = query.where(PaymentAttempt.order_id == order_id)
    if since:
        if since.tzinfo is None:
            raise CommandProblem(422, "TIMEZONE_REQUIRED")
        query = query.where(PaymentAttempt.created_at >= since)
    if reconciliation == "UNCHECKED":
        query = query.where(PaymentAttempt.checked_at.is_(None))
    elif reconciliation == "CHECKED":
        query = query.where(PaymentAttempt.checked_at.is_not(None))
    elif reconciliation == "EXCEPTION":
        query = query.where(
            exists(
                select(PaymentCapture.id).where(
                    PaymentCapture.attempt_id == PaymentAttempt.id,
                    PaymentCapture.outcome != "CONFIRMED",
                )
            )
            | exists(
                select(PaymentReconciliation.id).where(
                    PaymentReconciliation.payment_attempt_id == PaymentAttempt.id,
                    PaymentReconciliation.outcome != "CHECKED",
                )
            )
            | exists(
                select(PaymentEvent.id).where(
                    PaymentEvent.attempt_id == PaymentAttempt.id,
                    PaymentEvent.outcome.in_(("PAYMENT_LINK_MISMATCH", "PAYMENT_CAPTURE_MISMATCH")),
                )
            )
        )
    rows = list(await db.scalars(query.order_by(PaymentAttempt.id).limit(limit + 1)))
    return _page(rows, limit, AttemptEntry)


@router.get("/refunds")
async def refunds(
    store_id: UUID,
    db: Db,
    actor: Actor,
    after: UUID | None = None,
    limit: Limit = 25,
    state: Literal["REQUESTED", "PROCESSING", "SETTLED", "REVIEW"] | None = None,
    order_id: UUID | None = None,
) -> AttemptPage[RefundEntry]:
    await _staff(db, actor, PermissionCode.REFUND_DECIDE, store_id)
    query = (
        select(RefundRequest)
        .join(PaymentCapture, PaymentCapture.id == RefundRequest.capture_id)
        .join(Order, Order.id == PaymentCapture.order_id)
        .where(Order.store_id == store_id)
    )
    if after:
        query = query.where(RefundRequest.id > after)
    if state:
        query = query.where(RefundRequest.state == state)
    if order_id:
        query = query.where(PaymentCapture.order_id == order_id)
    rows = list(await db.scalars(query.order_by(RefundRequest.id).limit(limit + 1)))
    return _page(rows, limit, RefundEntry)


def _refund_details(refund, processing):
    return RefundDetails(
        **RefundEntry.model_validate(refund).model_dump(),
        processing=RefundProcessing.model_validate(processing) if processing else None,
    )


@router.get("/refunds/{refund_id}")
async def refund_details(store_id: UUID, refund_id: UUID, db: Db, actor: Actor) -> RefundDetails:
    await _staff(db, actor, PermissionCode.REFUND_DECIDE, store_id)
    row = (
        await db.execute(
            select(RefundRequest, RefundAttempt)
            .join(PaymentCapture, PaymentCapture.id == RefundRequest.capture_id)
            .join(Order, Order.id == PaymentCapture.order_id)
            .outerjoin(RefundAttempt, RefundAttempt.refund_id == RefundRequest.id)
            .where(Order.store_id == store_id, RefundRequest.id == refund_id)
        )
    ).one_or_none()
    if row is None:
        raise CommandProblem(404, "REFUND_NOT_FOUND")
    return _refund_details(*row)


@router.get("/attempts/{attempt_id}")
async def attempt_details(store_id: UUID, attempt_id: UUID, db: Db, actor: Actor) -> AttemptDetails:
    await _staff(db, actor, PermissionCode.REFUND_DECIDE, store_id)
    attempt = await _attempt(db, store_id, attempt_id)
    rows = await db.execute(
        select(PaymentCapture, RefundRequest, RefundAttempt)
        .outerjoin(RefundRequest, RefundRequest.capture_id == PaymentCapture.id)
        .outerjoin(RefundAttempt, RefundAttempt.refund_id == RefundRequest.id)
        .where(PaymentCapture.attempt_id == attempt_id)
        .order_by(PaymentCapture.recorded_at, RefundRequest.created_at)
    )
    grouped: dict[UUID, tuple[PaymentCapture, list[RefundDetails]]] = {}
    for capture, refund, processing in rows:
        detail = grouped.setdefault(capture.id, (capture, []))[1]
        if refund:
            detail.append(_refund_details(refund, processing))
    captures = []
    for capture, detail in grouped.values():
        settled = sum(item.amount_paise for item in detail if item.state == "SETTLED")
        pending = sum(
            item.amount_paise for item in detail if item.state in {"REQUESTED", "PROCESSING"}
        )
        review = sum(item.amount_paise for item in detail if item.state == "REVIEW")
        captures.append(
            CaptureDetails(
                id=capture.id,
                remote_payment_id=capture.remote_payment_id,
                currency=capture.currency,
                outcome=capture.outcome,
                captured_paise=capture.amount_paise,
                refunded_paise=settled,
                pending_paise=pending,
                under_review_paise=review,
                refundable_paise=capture.amount_paise - settled - pending - review
                if capture.currency == "INR"
                else 0,
                recorded_at=capture.recorded_at,
                refunds=detail,
            )
        )
    observations = await db.scalars(
        select(PaymentEvent)
        .where(PaymentEvent.attempt_id == attempt_id)
        .order_by(PaymentEvent.received_at.desc(), PaymentEvent.id)
        .limit(50)
    )
    checks = await db.scalars(
        select(PaymentReconciliation)
        .where(PaymentReconciliation.payment_attempt_id == attempt_id)
        .order_by(PaymentReconciliation.checked_at.desc(), PaymentReconciliation.id)
        .limit(25)
    )
    return AttemptDetails(
        **AttemptEntry.model_validate(attempt).model_dump(),
        captures=captures,
        observations=[ProviderEvent.model_validate(row) for row in observations],
        reconciliation=[ReconciliationCheck.model_validate(row) for row in checks],
    )


@router.post("/attempts/{attempt_id}/check")
async def check_attempt(
    store_id: UUID, attempt_id: UUID, body: CheckRequest, key: RequestId, db: Db, actor: Actor
) -> ReconciliationCheck:
    await _staff(db, actor, PermissionCode.REFUND_DECIDE, store_id)

    async def execute():
        await db.execute(
            select(
                func.pg_advisory_xact_lock(func.hashtextextended(f"payment-check:{attempt_id}", 0))
            )
        )
        attempt = await _attempt(db, store_id, attempt_id)
        now = datetime.now(UTC)
        if attempt.checked_at and attempt.checked_at > now - CHECK_INTERVAL:
            raise CommandProblem(409, "PAYMENT_CHECK_RECENTLY_PERFORMED")
        provider = configured_provider()
        if attempt.provider != provider.name or not attempt.remote_link_id:
            raise CommandProblem(409, "PAYMENT_PROVIDER_REFERENCE_UNAVAILABLE")
        outcome, accepted = "CHECKED", 0
        try:
            async with db.begin_nested():
                for notice, digest in await provider_notices(
                    provider, attempt.id, attempt.remote_link_id
                ):
                    await record_notice(db, provider.name, notice, digest)
                    accepted += 1
        except CommandProblem as error:
            outcome, accepted = error.code, 0
        attempt.checked_at = now
        row = PaymentReconciliation(
            payment_attempt_id=attempt.id, outcome=outcome, capture_count=accepted, checked_at=now
        )
        db.add(row)
        record_event(
            db,
            action="payments.reconciliation.check",
            outcome="SUCCESS",
            target_type="payment_attempt",
            target_id=attempt_id,
            actor_user_id=actor.user_id,
            request_id=key,
            store_id=store_id,
            facts={"reason": body.reason, "outcome": outcome},
        )
        await db.flush()
        return ReconciliationCheck.model_validate(row)

    return await commit_command(
        db, actor.user_id, key, f"payments:check:{attempt_id}", body, ReconciliationCheck, execute
    )
