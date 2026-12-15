from datetime import datetime
from uuid import UUID, uuid4

from sqlalchemy import (
    BigInteger,
    CheckConstraint,
    DateTime,
    ForeignKey,
    ForeignKeyConstraint,
    Index,
    String,
    func,
)
from sqlalchemy.dialects.postgresql import JSONB
from sqlalchemy.orm import Mapped, mapped_column

from app.db.base import Base


class SupportCase(Base):
    __tablename__ = "support_cases"
    __table_args__ = (
        ForeignKeyConstraint(["order_id", "store_id"], ["orders.id", "orders.store_id"]),
        CheckConstraint(
            "revision > 0 AND state IN ('OPEN','UNDER_REVIEW','WAITING_CUSTOMER',"
            "'RESOLUTION_PROPOSED','ESCALATED','RESOLVED','CLOSED')",
            name="ck_support_case_state",
        ),
        Index("ix_support_case_store_state", "store_id", "state", "id"),
        Index("ix_support_case_customer", "customer_id", "id"),
    )

    id: Mapped[UUID] = mapped_column(primary_key=True, default=uuid4)
    order_id: Mapped[UUID]
    store_id: Mapped[UUID]
    customer_id: Mapped[UUID] = mapped_column(ForeignKey("customer_profiles.user_id"))
    order_item_id: Mapped[UUID | None] = mapped_column(ForeignKey("order_items.id"))
    handler_id: Mapped[UUID | None] = mapped_column(ForeignKey("users.id"))
    category: Mapped[str] = mapped_column(String(24))
    requested_items: Mapped[dict | None] = mapped_column(JSONB)
    state: Mapped[str] = mapped_column(String(24), server_default="OPEN")
    revision: Mapped[int] = mapped_column(server_default="1")
    created_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), server_default=func.now())


class CaseMessage(Base):
    __tablename__ = "support_case_messages"
    __table_args__ = (
        CheckConstraint("visibility IN ('CUSTOMER','INTERNAL')", name="ck_support_case_visibility"),
    )

    id: Mapped[UUID] = mapped_column(primary_key=True, default=uuid4)
    case_id: Mapped[UUID] = mapped_column(ForeignKey("support_cases.id"), index=True)
    author_id: Mapped[UUID] = mapped_column(ForeignKey("users.id"))
    visibility: Mapped[str] = mapped_column(String(10))
    message: Mapped[str] = mapped_column(String(2000))
    created_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), server_default=func.now())


class CaseEvent(Base):
    __tablename__ = "support_case_events"

    id: Mapped[UUID] = mapped_column(primary_key=True, default=uuid4)
    case_id: Mapped[UUID] = mapped_column(ForeignKey("support_cases.id"), index=True)
    actor_id: Mapped[UUID] = mapped_column(ForeignKey("users.id"))
    from_state: Mapped[str | None] = mapped_column(String(24))
    to_state: Mapped[str] = mapped_column(String(24))
    reason: Mapped[str] = mapped_column(String(120))
    request_id: Mapped[UUID]
    created_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), server_default=func.now())


class SupportDecision(Base):
    __tablename__ = "support_case_decisions"
    __table_args__ = (
        CheckConstraint(
            "kind IN ('REFUND','OFFLINE_REFUND','EXPLANATION','RETURN_REVIEWED')",
            name="ck_support_case_decision_kind",
        ),
    )

    id: Mapped[UUID] = mapped_column(primary_key=True, default=uuid4)
    case_id: Mapped[UUID] = mapped_column(ForeignKey("support_cases.id"), index=True)
    actor_id: Mapped[UUID] = mapped_column(ForeignKey("users.id"))
    kind: Mapped[str] = mapped_column(String(20))
    reason: Mapped[str] = mapped_column(String(500))
    refund_id: Mapped[UUID | None] = mapped_column(
        ForeignKey("payment_refund_requests.id"), unique=True
    )
    request_id: Mapped[UUID]
    created_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), server_default=func.now())


class OfflineRefund(Base):
    __tablename__ = "support_offline_refunds"
    __table_args__ = (
        CheckConstraint(
            "amount_paise > 0 AND"
            " ((confirmed_by IS NULL AND confirmed_at IS NULL AND payout_ref IS NULL)"
            " OR (confirmed_by IS NOT NULL AND confirmed_at IS NOT NULL"
            " AND payout_ref IS NOT NULL))",
            name="ck_support_offline_refund_settlement",
        ),
    )

    id: Mapped[UUID] = mapped_column(primary_key=True, default=uuid4)
    case_id: Mapped[UUID] = mapped_column(ForeignKey("support_cases.id"), index=True)
    order_id: Mapped[UUID] = mapped_column(ForeignKey("orders.id"), index=True)
    requested_by: Mapped[UUID] = mapped_column(ForeignKey("users.id"))
    confirmed_by: Mapped[UUID | None] = mapped_column(ForeignKey("users.id"))
    amount_paise: Mapped[int] = mapped_column(BigInteger)
    payout_ref: Mapped[str | None] = mapped_column(String(96), unique=True)
    confirmed_at: Mapped[datetime | None] = mapped_column(DateTime(timezone=True))
    requested_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True), server_default=func.now()
    )


class CustomerReturn(Base):
    __tablename__ = "customer_returns"
    __table_args__ = (
        CheckConstraint(
            "state IN ('APPROVED','COLLECTED','RECEIVED','REVIEWED','CANCELLED')",
            name="ck_customer_return_state",
        ),
        CheckConstraint(
            "mode IN ('PICKUP','DROPOFF','NO_COLLECTION') "
            "AND revision > 0 AND refund_cap_paise >= 0",
            name="ck_customer_return_fields",
        ),
    )
    case_id: Mapped[UUID] = mapped_column(ForeignKey("support_cases.id"), primary_key=True)
    order_id: Mapped[UUID] = mapped_column(ForeignKey("orders.id"), index=True)
    state: Mapped[str] = mapped_column(String(16))
    mode: Mapped[str] = mapped_column(String(16))
    revision: Mapped[int]
    lines: Mapped[list] = mapped_column(JSONB)
    refund_cap_paise: Mapped[int] = mapped_column(BigInteger)
    rider_id: Mapped[UUID | None] = mapped_column(ForeignKey("users.id"))
    received_bin_id: Mapped[UUID | None] = mapped_column(ForeignKey("bins.id"))
    approved_by: Mapped[UUID] = mapped_column(ForeignKey("users.id"))
    received_by: Mapped[UUID | None] = mapped_column(ForeignKey("users.id"))
    created_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), server_default=func.now())
