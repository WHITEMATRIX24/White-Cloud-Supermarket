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
    UniqueConstraint,
    func,
    text,
)
from sqlalchemy.orm import Mapped, mapped_column

from app.db.base import Base


class PaymentAttempt(Base):
    __tablename__ = "payment_attempts"
    __table_args__ = (
        UniqueConstraint("order_id", "request_id", name="uq_payment_attempt_request"),
        UniqueConstraint("provider", "remote_link_id", name="uq_payment_attempt_provider_link"),
        UniqueConstraint("id", "provider", "order_id", name="uq_payment_attempt_scope"),
        CheckConstraint(
            "state IN ('CREATING','OPEN','FAILED','EXPIRED','CAPTURED')",
            name="ck_payment_attempt_state",
        ),
    )

    id: Mapped[UUID] = mapped_column(primary_key=True, default=uuid4)
    order_id: Mapped[UUID] = mapped_column(ForeignKey("orders.id"))
    request_id: Mapped[UUID]
    provider: Mapped[str] = mapped_column(String(24))
    remote_link_id: Mapped[str | None] = mapped_column(String(96))
    hosted_url: Mapped[str | None] = mapped_column(String(512))
    state: Mapped[str] = mapped_column(String(12), server_default="CREATING")
    expires_at: Mapped[datetime] = mapped_column(DateTime(timezone=True))
    created_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), server_default=func.now())
    checked_at: Mapped[datetime | None] = mapped_column(DateTime(timezone=True))


class PaymentCapture(Base):
    __tablename__ = "payment_captures"
    __table_args__ = (
        ForeignKeyConstraint(
            ["attempt_id", "provider", "order_id"],
            ["payment_attempts.id", "payment_attempts.provider", "payment_attempts.order_id"],
        ),
        UniqueConstraint("provider", "remote_payment_id", name="uq_payment_provider_capture"),
        CheckConstraint("amount_paise > 0", name="ck_payment_capture_amount"),
        Index(
            "uq_confirming_capture",
            "order_id",
            unique=True,
            postgresql_where=text("outcome = 'CONFIRMED'"),
        ),
    )

    id: Mapped[UUID] = mapped_column(primary_key=True, default=uuid4)
    attempt_id: Mapped[UUID]
    order_id: Mapped[UUID]
    provider: Mapped[str] = mapped_column(String(24))
    remote_payment_id: Mapped[str] = mapped_column(String(96))
    amount_paise: Mapped[int] = mapped_column(BigInteger)
    currency: Mapped[str] = mapped_column(String(3))
    outcome: Mapped[str] = mapped_column(String(64))
    recorded_at: Mapped[datetime] = mapped_column(DateTime(timezone=True))


class PaymentEvent(Base):
    __tablename__ = "payment_events"
    __table_args__ = (UniqueConstraint("provider", "event_id", name="uq_payment_provider_event"),)

    id: Mapped[UUID] = mapped_column(primary_key=True, default=uuid4)
    provider: Mapped[str] = mapped_column(String(24))
    event_id: Mapped[str] = mapped_column(String(128))
    payload_digest: Mapped[str] = mapped_column(String(64))
    event_type: Mapped[str] = mapped_column(String(48))
    attempt_id: Mapped[UUID | None] = mapped_column(ForeignKey("payment_attempts.id"))
    capture_id: Mapped[UUID | None] = mapped_column(ForeignKey("payment_captures.id"))
    outcome: Mapped[str] = mapped_column(String(64))
    received_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True), server_default=func.now()
    )


class RefundRequest(Base):
    __tablename__ = "payment_refund_requests"
    __table_args__ = (
        CheckConstraint("amount_paise > 0", name="ck_payment_refund_amount"),
        UniqueConstraint("capture_id", "request_id", name="uq_payment_refund_request"),
        CheckConstraint(
            "state IN ('REQUESTED','PROCESSING','SETTLED','REVIEW')",
            name="ck_payment_refund_state",
        ),
        Index(
            "uq_payment_refund_processing",
            "capture_id",
            unique=True,
            postgresql_where=text("state = 'PROCESSING'"),
        ),
    )

    id: Mapped[UUID] = mapped_column(primary_key=True, default=uuid4)
    capture_id: Mapped[UUID] = mapped_column(ForeignKey("payment_captures.id"), index=True)
    request_id: Mapped[UUID]
    amount_paise: Mapped[int] = mapped_column(BigInteger)
    reason: Mapped[str] = mapped_column(String(64))
    state: Mapped[str] = mapped_column(String(16), server_default="REQUESTED")
    created_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), server_default=func.now())


class RefundAttempt(Base):
    __tablename__ = "payment_refund_attempts"
    __table_args__ = (
        UniqueConstraint("provider", "remote_refund_id", name="uq_payment_provider_refund"),
        CheckConstraint("tries > 0", name="ck_payment_refund_attempt_tries"),
    )

    refund_id: Mapped[UUID] = mapped_column(
        ForeignKey("payment_refund_requests.id"), primary_key=True
    )
    provider: Mapped[str] = mapped_column(String(24))
    remote_refund_id: Mapped[str | None] = mapped_column(String(96))
    tries: Mapped[int]
    last_tried_at: Mapped[datetime] = mapped_column(DateTime(timezone=True))
    provider_status: Mapped[str | None] = mapped_column(String(16))
    last_error: Mapped[str | None] = mapped_column(String(64))


class PaymentReconciliation(Base):
    __tablename__ = "payment_reconciliation_runs"

    id: Mapped[UUID] = mapped_column(primary_key=True, default=uuid4)
    payment_attempt_id: Mapped[UUID] = mapped_column(ForeignKey("payment_attempts.id"), index=True)
    outcome: Mapped[str] = mapped_column(String(64))
    capture_count: Mapped[int]
    checked_at: Mapped[datetime] = mapped_column(DateTime(timezone=True))


class RefundItemAllocation(Base):
    __tablename__ = "payment_refund_item_allocations"
    __table_args__ = (CheckConstraint("amount_paise > 0", name="ck_refund_item_allocation_amount"),)

    refund_id: Mapped[UUID] = mapped_column(
        ForeignKey("payment_refund_requests.id"), primary_key=True
    )
    order_item_id: Mapped[UUID] = mapped_column(ForeignKey("order_items.id"), primary_key=True)
    amount_paise: Mapped[int] = mapped_column(BigInteger)
