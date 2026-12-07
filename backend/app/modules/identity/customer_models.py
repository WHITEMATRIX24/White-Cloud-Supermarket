from datetime import datetime
from uuid import UUID, uuid4

from sqlalchemy import CheckConstraint, DateTime, ForeignKeyConstraint, Index, String, func, text
from sqlalchemy.orm import Mapped, mapped_column

from app.db.base import Base


class CustomerProfile(Base):
    __tablename__ = "customer_profiles"
    __table_args__ = (
        ForeignKeyConstraint(["user_id", "account_type"], ["users.id", "users.account_type"]),
        CheckConstraint("account_type = 'CUSTOMER'", name="ck_customer_profiles_account_type"),
        CheckConstraint("revision > 0", name="ck_customer_profile_revision"),
    )

    user_id: Mapped[UUID] = mapped_column(primary_key=True)
    account_type: Mapped[str] = mapped_column(String(8), server_default="CUSTOMER")
    phone_e164: Mapped[str] = mapped_column(String(16), unique=True)
    phone_verified_at: Mapped[datetime] = mapped_column(DateTime(timezone=True))
    display_name: Mapped[str | None] = mapped_column(String(120))
    revision: Mapped[int] = mapped_column(server_default="1")


class CustomerOtpChallenge(Base):
    __tablename__ = "customer_otp_challenges"
    __table_args__ = (
        CheckConstraint("failed_attempts BETWEEN 0 AND 5", name="ck_customer_otp_attempts"),
        Index(
            "uq_customer_otp_open_phone",
            "phone_e164",
            unique=True,
            postgresql_where=text("superseded_at IS NULL AND consumed_at IS NULL"),
        ),
    )

    id: Mapped[UUID] = mapped_column(primary_key=True, default=uuid4)
    phone_e164: Mapped[str] = mapped_column(String(16))
    code_digest: Mapped[str] = mapped_column(String(64))
    created_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), server_default=func.now())
    expires_at: Mapped[datetime] = mapped_column(DateTime(timezone=True))
    sent_at: Mapped[datetime | None] = mapped_column(DateTime(timezone=True))
    consumed_at: Mapped[datetime | None] = mapped_column(DateTime(timezone=True))
    superseded_at: Mapped[datetime | None] = mapped_column(DateTime(timezone=True))
    failed_attempts: Mapped[int] = mapped_column(server_default="0")
