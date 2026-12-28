from datetime import datetime
from uuid import UUID, uuid4

from sqlalchemy import (
    CheckConstraint,
    DateTime,
    ForeignKey,
    ForeignKeyConstraint,
    Index,
    LargeBinary,
    String,
    func,
)
from sqlalchemy.orm import Mapped, mapped_column

from app.db.base import Base


class StaffProfile(Base):
    __tablename__ = "staff_profiles"
    __table_args__ = (
        ForeignKeyConstraint(["user_id", "account_type"], ["users.id", "users.account_type"]),
        CheckConstraint("account_type = 'STAFF'", name="ck_staff_profiles_account_type"),
        CheckConstraint(
            "login_name ~ '^[a-z0-9][a-z0-9._-]{2,63}$'", name="ck_staff_profiles_login_name"
        ),
    )

    user_id: Mapped[UUID] = mapped_column(primary_key=True)
    account_type: Mapped[str] = mapped_column(String(8), server_default="STAFF")
    employee_code: Mapped[str] = mapped_column(String(64), unique=True)
    login_name: Mapped[str] = mapped_column(String(64), unique=True)
    display_name: Mapped[str] = mapped_column(String(120))


class StaffCredential(Base):
    __tablename__ = "staff_credentials"

    staff_id: Mapped[UUID] = mapped_column(ForeignKey("staff_profiles.user_id"), primary_key=True)
    password_hash: Mapped[str] = mapped_column(String(255))
    changed_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), server_default=func.now())


class MfaCredential(Base):
    __tablename__ = "mfa_credentials"
    __table_args__ = (
        CheckConstraint(
            "(verified_at IS NULL) = (last_time_step IS NULL)", name="ck_mfa_credentials_verified"
        ),
    )

    staff_id: Mapped[UUID] = mapped_column(ForeignKey("staff_profiles.user_id"), primary_key=True)
    encrypted_secret: Mapped[bytes] = mapped_column(LargeBinary)
    verified_at: Mapped[datetime | None] = mapped_column(DateTime(timezone=True))
    last_time_step: Mapped[int | None]


class AuthSession(Base):
    __tablename__ = "auth_sessions"
    __table_args__ = (
        CheckConstraint("access_expires_at <= expires_at", name="ck_auth_sessions_access_expiry"),
    )

    id: Mapped[UUID] = mapped_column(primary_key=True, default=uuid4)
    user_id: Mapped[UUID] = mapped_column(ForeignKey("users.id"), index=True)
    access_token_hash: Mapped[str] = mapped_column(String(64), unique=True)
    created_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), server_default=func.now())
    access_expires_at: Mapped[datetime] = mapped_column(DateTime(timezone=True))
    expires_at: Mapped[datetime] = mapped_column(DateTime(timezone=True))
    revoked_at: Mapped[datetime | None] = mapped_column(DateTime(timezone=True))
    mfa_verified_at: Mapped[datetime | None] = mapped_column(DateTime(timezone=True))


class RefreshToken(Base):
    __tablename__ = "refresh_tokens"

    token_hash: Mapped[str] = mapped_column(String(64), primary_key=True)
    session_id: Mapped[UUID] = mapped_column(ForeignKey("auth_sessions.id"), index=True)
    issued_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), server_default=func.now())
    used_at: Mapped[datetime | None] = mapped_column(DateTime(timezone=True))


class StaffAvailability(Base):
    __tablename__ = "staff_availability"
    __table_args__ = (
        CheckConstraint(
            "role_code IN ('PICKER_PACKER','RIDER')", name="ck_staff_availability_role"
        ),
        CheckConstraint(
            "status IN ('AVAILABLE','ON_BREAK','OFFLINE')", name="ck_staff_availability_status"
        ),
        Index("ix_staff_availability_store", "store_id", "role_code"),
    )
    user_id: Mapped[UUID] = mapped_column(ForeignKey("users.id"), primary_key=True)
    store_id: Mapped[UUID] = mapped_column(ForeignKey("stores.id"))
    session_id: Mapped[UUID] = mapped_column(ForeignKey("auth_sessions.id"))
    role_code: Mapped[str] = mapped_column(String(32))
    status: Mapped[str] = mapped_column(String(12))
    expires_at: Mapped[datetime] = mapped_column(DateTime(timezone=True))
