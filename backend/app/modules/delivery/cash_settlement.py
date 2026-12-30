from datetime import UTC, datetime
from uuid import UUID

from pydantic import BaseModel, ConfigDict, Field
from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession

from app.core.problems import CommandProblem
from app.modules.audit.service import record_event
from app.modules.delivery.proof_models import DoorPayment
from app.modules.delivery.returns_models import CashSettlement, CashSettlementItem
from app.modules.identity.staff_models import StaffProfile
from app.modules.orders.carts import Body
from app.modules.orders.models import Order
from app.modules.platform.stores import lock_operating_store


class CashReceipt(Body):
    rider_id: UUID
    order_ids: list[UUID] = Field(min_length=1, max_length=200)
    received_paise: int = Field(strict=True, ge=0, le=10**12)


class CashVarianceReview(Body):
    reason: str = Field(min_length=8, max_length=500)


class SettlementView(BaseModel):
    model_config = ConfigDict(from_attributes=True)
    id: UUID
    rider_id: UUID
    expected_paise: int
    received_paise: int
    variance_paise: int
    state: str


class SettlementDetail(SettlementView):
    received_by: UUID
    received_at: datetime
    reviewed_by: UUID | None
    reviewed_at: datetime | None
    review_reason: str | None
    order_ids: list[UUID]


class CashCollectionView(BaseModel):
    order_id: UUID
    public_ref: str
    rider_id: UUID
    rider_name: str | None
    amount_paise: int
    collected_at: datetime


async def unsettled_collections(
    db: AsyncSession, store: UUID, after: UUID | None, limit: int
) -> list[CashCollectionView]:
    query = (
        select(DoorPayment, Order.public_ref, StaffProfile.display_name)
        .join(Order, Order.id == DoorPayment.order_id)
        .outerjoin(StaffProfile, StaffProfile.user_id == DoorPayment.rider_id)
        .outerjoin(CashSettlementItem, CashSettlementItem.order_id == DoorPayment.order_id)
        .where(
            Order.store_id == store,
            DoorPayment.method == "CASH",
            CashSettlementItem.order_id.is_(None),
        )
    )
    if after:
        query = query.where(DoorPayment.order_id > after)
    rows = (await db.execute(query.order_by(DoorPayment.order_id).limit(limit))).all()
    return [
        CashCollectionView(
            order_id=p.order_id,
            public_ref=ref,
            rider_id=p.rider_id,
            rider_name=name,
            amount_paise=p.amount_paise,
            collected_at=p.collected_at,
        )
        for p, ref, name in rows
    ]


async def settlement_detail(db: AsyncSession, store: UUID, identifier: UUID) -> SettlementDetail:
    row = await db.get(CashSettlement, identifier)
    if row is None or row.store_id != store:
        raise CommandProblem(404, "CASH_SETTLEMENT_NOT_FOUND")
    orders = await db.scalars(
        select(CashSettlementItem.order_id)
        .where(CashSettlementItem.settlement_id == row.id)
        .order_by(CashSettlementItem.order_id)
    )
    return SettlementDetail(
        **SettlementView.model_validate(row).model_dump(),
        received_by=row.received_by,
        received_at=row.received_at,
        reviewed_by=row.reviewed_by,
        reviewed_at=row.reviewed_at,
        review_reason=row.review_reason,
        order_ids=list(orders),
    )


async def receive_cash(
    db: AsyncSession, store: UUID, actor: UUID, key: UUID, body: CashReceipt
) -> SettlementView:
    await lock_operating_store(db, store)
    payment_ids = set(body.order_ids)
    if len(payment_ids) != len(body.order_ids):
        raise CommandProblem(422, "CASH_SETTLEMENT_DUPLICATE_ORDER")
    payments = list(
        await db.scalars(
            select(DoorPayment)
            .join(Order, Order.id == DoorPayment.order_id)
            .where(
                DoorPayment.order_id.in_(payment_ids),
                DoorPayment.rider_id == body.rider_id,
                Order.store_id == store,
                DoorPayment.method == "CASH",
            )
        )
    )
    if len(payments) != len(payment_ids):
        raise CommandProblem(404, "CASH_COLLECTION_NOT_FOUND_IN_SCOPE")
    if await db.scalar(
        select(CashSettlementItem.order_id)
        .where(CashSettlementItem.order_id.in_(payment_ids))
        .limit(1)
    ):
        raise CommandProblem(409, "CASH_COLLECTION_ALREADY_SETTLED")
    expected = sum(row.amount_paise for row in payments)
    row = CashSettlement(
        store_id=store,
        rider_id=body.rider_id,
        received_by=actor,
        expected_paise=expected,
        received_paise=body.received_paise,
        state="VERIFIED" if expected == body.received_paise else "VARIANCE",
    )
    db.add(row)
    await db.flush()
    db.add_all(
        CashSettlementItem(order_id=entry.order_id, settlement_id=row.id) for entry in payments
    )
    _audit(db, row, actor, key, "receive")
    return SettlementView.model_validate(row)


async def resolve_variance(
    db: AsyncSession,
    store: UUID,
    identifier: UUID,
    actor: UUID,
    key: UUID,
    body: CashVarianceReview,
    *,
    super_admin: bool = False,
) -> SettlementView:
    await lock_operating_store(db, store)
    row = await db.get(CashSettlement, identifier, with_for_update=True)
    if row is None or row.store_id != store:
        raise CommandProblem(404, "CASH_SETTLEMENT_NOT_FOUND")
    if row.state != "VARIANCE":
        raise CommandProblem(409, "CASH_SETTLEMENT_VARIANCE_NOT_OPEN")
    if row.received_by == actor and not super_admin:
        raise CommandProblem(403, "CASH_VARIANCE_REQUIRES_SEPARATE_REVIEWER")
    row.state = "VARIANCE_RESOLVED"
    row.reviewed_at = datetime.now(UTC)
    row.reviewed_by = actor
    row.review_reason = body.reason
    _audit(db, row, actor, key, "variance_review")
    return SettlementView.model_validate(row)


def _audit(db: AsyncSession, row: CashSettlement, actor: UUID, key: UUID, action: str) -> None:
    record_event(
        db,
        action=f"delivery.cash_settlement.{action}",
        outcome="SUCCESS",
        target_type="cash_settlement",
        target_id=row.id,
        actor_user_id=actor,
        store_id=row.store_id,
        request_id=key,
        facts={
            "state": row.state,
            "expected_paise": str(row.expected_paise),
            "received_paise": str(row.received_paise),
            "variance_paise": str(row.variance_paise),
        },
    )
