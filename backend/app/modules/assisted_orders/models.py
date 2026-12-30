from datetime import datetime
from uuid import UUID, uuid4

from sqlalchemy import (
    BigInteger,
    CheckConstraint,
    DateTime,
    ForeignKey,
    ForeignKeyConstraint,
    String,
    func,
)
from sqlalchemy.orm import Mapped, mapped_column

from app.db.base import Base


class AssistedOrderSession(Base):
    __tablename__ = "assisted_order_sessions"
    __table_args__ = (
        ForeignKeyConstraint(["cart_id", "customer_id"], ["carts.id", "carts.customer_id"]),
        ForeignKeyConstraint(["order_id", "store_id"], ["orders.id", "orders.store_id"]),
        CheckConstraint("expires_at > created_at", name="ck_assisted_session_expiry"),
        CheckConstraint(
            "(consented_at IS NULL) = (call_ref IS NULL)",
            name="ck_assisted_consent_context",
        ),
        CheckConstraint(
            "(order_id IS NULL) = (confirmed_at IS NULL) AND"
            " (order_id IS NULL OR (consented_at IS NOT NULL AND quote_id IS NOT NULL))",
            name="ck_assisted_order_confirmation",
        ),
    )

    id: Mapped[UUID] = mapped_column(primary_key=True, default=uuid4)
    customer_id: Mapped[UUID] = mapped_column(ForeignKey("customer_profiles.user_id"))
    agent_id: Mapped[UUID] = mapped_column(ForeignKey("users.id"))
    store_id: Mapped[UUID] = mapped_column(ForeignKey("stores.id"))
    cart_id: Mapped[UUID | None]
    quote_id: Mapped[UUID | None] = mapped_column(ForeignKey("checkout_quotes.id"))
    order_id: Mapped[UUID | None] = mapped_column(unique=True)
    call_ref: Mapped[str | None] = mapped_column(String(80))
    consented_at: Mapped[datetime | None] = mapped_column(DateTime(timezone=True))
    confirmed_at: Mapped[datetime | None] = mapped_column(DateTime(timezone=True))
    created_at: Mapped[datetime] = mapped_column(DateTime(timezone=True))
    expires_at: Mapped[datetime] = mapped_column(DateTime(timezone=True))


class AssistedSessionCancellation(Base):
    __tablename__ = "assisted_session_cancellations"

    session_id: Mapped[UUID] = mapped_column(
        ForeignKey("assisted_order_sessions.id"), primary_key=True
    )
    cancelled_at: Mapped[datetime] = mapped_column(DateTime(timezone=True))


class DoorCollection(Base):
    __tablename__ = "order_door_collections"
    __table_args__ = (
        CheckConstraint("amount_paise > 0", name="ck_door_collection_amount"),
        CheckConstraint(
            "state IN ('COLLECTION_DUE','COLLECTION_FAILED','PAID','VOIDED')",
            name="ck_door_collection_state",
        ),
    )

    order_id: Mapped[UUID] = mapped_column(ForeignKey("orders.id"), primary_key=True)
    authorized_by: Mapped[UUID] = mapped_column(ForeignKey("users.id"))
    amount_paise: Mapped[int] = mapped_column(BigInteger)
    state: Mapped[str] = mapped_column(String(20), server_default="COLLECTION_DUE")
    authorized_at: Mapped[datetime] = mapped_column(DateTime(timezone=True))
    due_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), index=True)


class AssistedPaymentMessage(Base):
    __tablename__ = "assisted_payment_messages"
    __table_args__ = (
        CheckConstraint(
            "state IN ('QUEUED','SENT','EXPIRED','REVIEW')",
            name="ck_assisted_payment_message_state",
        ),
    )

    order_id: Mapped[UUID] = mapped_column(ForeignKey("orders.id"), primary_key=True)
    session_id: Mapped[UUID] = mapped_column(ForeignKey("assisted_order_sessions.id"), unique=True)
    state: Mapped[str] = mapped_column(String(12), server_default="QUEUED")
    claimed_at: Mapped[datetime | None] = mapped_column(DateTime(timezone=True))
    attempt_id: Mapped[UUID | None] = mapped_column(ForeignKey("payment_attempts.id"))
    sent_at: Mapped[datetime | None] = mapped_column(DateTime(timezone=True))
    created_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), server_default=func.now())
    expires_at: Mapped[datetime] = mapped_column(DateTime(timezone=True))
