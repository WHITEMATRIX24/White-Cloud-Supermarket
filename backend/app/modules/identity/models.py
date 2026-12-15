from datetime import datetime
from uuid import UUID, uuid4

from sqlalchemy import (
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


class User(Base):
    __tablename__ = "users"
    __table_args__ = (
        CheckConstraint("account_type IN ('CUSTOMER', 'STAFF')", name="ck_users_account_type"),
        CheckConstraint("status IN ('ACTIVE', 'SUSPENDED', 'DISABLED')", name="ck_users_status"),
        UniqueConstraint("id", "account_type", name="uq_users_id_account_type"),
    )

    id: Mapped[UUID] = mapped_column(primary_key=True, default=uuid4)
    account_type: Mapped[str] = mapped_column(String(8))
    status: Mapped[str] = mapped_column(String(12), server_default="ACTIVE")
    created_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), server_default=func.now())


class Role(Base):
    __tablename__ = "roles"

    code: Mapped[str] = mapped_column(String(32), primary_key=True)
    name: Mapped[str] = mapped_column(String(80))
    requires_mfa: Mapped[bool]


class Permission(Base):
    __tablename__ = "permissions"
    __table_args__ = (
        CheckConstraint(
            "scope IN ('GLOBAL', 'STORE', 'OWNER', 'STORE_ASSIGNEE')",
            name="ck_permissions_scope",
        ),
    )

    code: Mapped[str] = mapped_column(String(64), primary_key=True)
    scope: Mapped[str] = mapped_column(String(16))


class RolePermission(Base):
    __tablename__ = "role_permissions"

    role_code: Mapped[str] = mapped_column(ForeignKey("roles.code"), primary_key=True)
    permission_code: Mapped[str] = mapped_column(ForeignKey("permissions.code"), primary_key=True)


class UserRole(Base):
    __tablename__ = "user_roles"
    __table_args__ = (
        ForeignKeyConstraint(["user_id", "account_type"], ["users.id", "users.account_type"]),
        UniqueConstraint("user_id", "request_id", name="uq_user_roles_request"),
        CheckConstraint(
            "(account_type = 'CUSTOMER' AND role_code = 'CUSTOMER' AND store_id IS NULL)"
            " OR (account_type = 'STAFF' AND role_code = 'SUPER_ADMIN' AND store_id IS NULL)"
            " OR (account_type = 'STAFF' AND role_code NOT IN ('CUSTOMER', 'SUPER_ADMIN')"
            " AND store_id IS NOT NULL)",
            name="ck_user_roles_scope",
        ),
        CheckConstraint(
            "revoked_by_id IS NULL OR revoked_at IS NOT NULL", name="ck_user_roles_revoke"
        ),
        Index(
            "uq_user_roles_active_global",
            "user_id",
            unique=True,
            postgresql_where=text("revoked_at IS NULL AND store_id IS NULL"),
        ),
        Index(
            "uq_user_roles_active_store_role",
            "user_id",
            "store_id",
            "role_code",
            unique=True,
            postgresql_where=text("revoked_at IS NULL AND store_id IS NOT NULL"),
        ),
        Index("ix_user_roles_store_id", "store_id"),
    )

    id: Mapped[UUID] = mapped_column(primary_key=True, default=uuid4)
    user_id: Mapped[UUID]
    account_type: Mapped[str] = mapped_column(String(8))
    role_code: Mapped[str] = mapped_column(ForeignKey("roles.code"))
    store_id: Mapped[UUID | None] = mapped_column(ForeignKey("stores.id"))
    request_id: Mapped[UUID]
    granted_by_id: Mapped[UUID | None] = mapped_column(ForeignKey("users.id"))
    granted_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), server_default=func.now())
    revoked_by_id: Mapped[UUID | None] = mapped_column(ForeignKey("users.id"))
    revoked_at: Mapped[datetime | None] = mapped_column(DateTime(timezone=True))
