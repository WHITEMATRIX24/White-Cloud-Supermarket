from datetime import datetime
from uuid import UUID, uuid4

from sqlalchemy import BigInteger, CheckConstraint, DateTime, ForeignKey, Index, String, func, text
from sqlalchemy.orm import Mapped, mapped_column

from app.db.base import Base


class DoorPayment(Base):
    __tablename__ = "delivery_door_payments"
    __table_args__ = (
        CheckConstraint(
            "amount_paise > 0 AND ((method = 'CASH' AND provider_reference IS NULL)"
            " OR (method = 'UPI' AND provider_reference IS NOT NULL))",
            name="ck_delivery_door_payment_amount_method",
        ),
    )

    order_id: Mapped[UUID] = mapped_column(
        ForeignKey("order_door_collections.order_id"), primary_key=True
    )
    attempt_id: Mapped[UUID] = mapped_column(ForeignKey("delivery_attempts.id"))
    rider_id: Mapped[UUID] = mapped_column(ForeignKey("users.id"))
    amount_paise: Mapped[int] = mapped_column(BigInteger)
    method: Mapped[str] = mapped_column(String(4))
    provider_reference: Mapped[str | None] = mapped_column(String(128), unique=True)
    request_id: Mapped[UUID]
    collected_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True), server_default=func.now()
    )


class DoorUpiSession(Base):
    __tablename__ = "delivery_upi_sessions"
    __table_args__ = (
        CheckConstraint(
            "amount_paise > 0 AND state IN ('CREATING','OPEN','PAID','REVIEW')",
            name="ck_delivery_upi_state",
        ),
    )

    id: Mapped[UUID] = mapped_column(primary_key=True, default=uuid4)
    order_id: Mapped[UUID] = mapped_column(
        ForeignKey("order_door_collections.order_id"), unique=True
    )
    attempt_id: Mapped[UUID] = mapped_column(ForeignKey("delivery_attempts.id"))
    amount_paise: Mapped[int] = mapped_column(BigInteger)
    state: Mapped[str] = mapped_column(String(8), server_default="CREATING")
    qr_id: Mapped[str | None] = mapped_column(String(96), unique=True)
    image_url: Mapped[str | None] = mapped_column(String(512))
    expires_at: Mapped[datetime] = mapped_column(DateTime(timezone=True))


class DeliveryOtp(Base):
    __tablename__ = "delivery_otp_challenges"
    __table_args__ = (
        CheckConstraint("failed_attempts BETWEEN 0 AND 5", name="ck_delivery_otp_attempts"),
        Index(
            "uq_delivery_open_otp",
            "attempt_id",
            unique=True,
            postgresql_where=text("revoked_at IS NULL AND consumed_at IS NULL"),
        ),
    )

    id: Mapped[UUID] = mapped_column(primary_key=True, default=uuid4)
    attempt_id: Mapped[UUID] = mapped_column(ForeignKey("delivery_attempts.id"))
    code_digest: Mapped[str] = mapped_column(String(64))
    created_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), server_default=func.now())
    expires_at: Mapped[datetime] = mapped_column(DateTime(timezone=True))
    sent_at: Mapped[datetime | None] = mapped_column(DateTime(timezone=True))
    revoked_at: Mapped[datetime | None] = mapped_column(DateTime(timezone=True))
    consumed_at: Mapped[datetime | None] = mapped_column(DateTime(timezone=True))
    failed_attempts: Mapped[int] = mapped_column(server_default="0")


class DeliveryProof(Base):
    __tablename__ = "delivery_proofs"
    __table_args__ = (CheckConstraint("bag_count > 0", name="ck_delivery_proof_bag_count"),)

    attempt_id: Mapped[UUID] = mapped_column(ForeignKey("delivery_attempts.id"), primary_key=True)
    order_id: Mapped[UUID] = mapped_column(ForeignKey("orders.id"), unique=True)
    challenge_id: Mapped[UUID] = mapped_column(
        ForeignKey("delivery_otp_challenges.id"), unique=True
    )
    rider_id: Mapped[UUID] = mapped_column(ForeignKey("users.id"))
    request_id: Mapped[UUID]
    bag_count: Mapped[int]
    verified_at: Mapped[datetime] = mapped_column(DateTime(timezone=True))
