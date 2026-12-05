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
from sqlalchemy.dialects.postgresql import ExcludeConstraint
from sqlalchemy.orm import Mapped, mapped_column

from app.db.base import Base


class CapacityPolicy(Base):
    __tablename__ = "capacity_policies"
    __table_args__ = (
        UniqueConstraint("store_id", "revision", name="uq_capacity_policy_revision"),
        UniqueConstraint(
            "id",
            "store_id",
            "max_orders",
            "max_item_units",
            name="uq_capacity_policy_limits",
        ),
        CheckConstraint(
            "starts_at < ends_at AND window_minutes BETWEEN 5 AND 240"
            " AND max_orders > 0 AND max_item_units > 0 AND revision > 0"
            " AND status IN ('ACTIVE','DISABLED')",
            name="ck_capacity_policy_bounds",
        ),
        ExcludeConstraint(
            ("store_id", "="),
            (text("tstzrange(starts_at, ends_at, '[)')"), "&&"),
            ops={"store_id": "public.gist_uuid_ops"},
            name="ex_capacity_policy_period",
        ),
    )

    id: Mapped[UUID] = mapped_column(primary_key=True, default=uuid4)
    store_id: Mapped[UUID] = mapped_column(ForeignKey("stores.id"))
    starts_at: Mapped[datetime] = mapped_column(DateTime(timezone=True))
    ends_at: Mapped[datetime] = mapped_column(DateTime(timezone=True))
    window_minutes: Mapped[int] = mapped_column(server_default="30")
    max_orders: Mapped[int]
    max_item_units: Mapped[int]
    status: Mapped[str] = mapped_column(String(8), server_default="ACTIVE")
    revision: Mapped[int]
    actor_id: Mapped[UUID] = mapped_column(ForeignKey("users.id"))
    reason: Mapped[str] = mapped_column(String(500))
    created_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), server_default=func.now())


class CapacityWindow(Base):
    __tablename__ = "capacity_windows"
    __table_args__ = (
        ForeignKeyConstraint(
            ["policy_id", "store_id", "max_orders", "max_item_units"],
            [
                "capacity_policies.id",
                "capacity_policies.store_id",
                "capacity_policies.max_orders",
                "capacity_policies.max_item_units",
            ],
        ),
        UniqueConstraint("store_id", "starts_at", name="uq_capacity_window_start"),
        UniqueConstraint("id", "store_id", name="uq_capacity_window_store"),
        CheckConstraint(
            "starts_at < ends_at AND revision > 0 AND status IN ('OPEN','SUSPENDED')",
            name="ck_capacity_window_bounds",
        ),
        CheckConstraint(
            "held_orders >= 0 AND committed_orders >= 0 AND consumed_orders >= 0 AND"
            " held_orders::bigint + committed_orders + consumed_orders <= max_orders",
            name="ck_capacity_window_orders",
        ),
        CheckConstraint(
            "held_item_units >= 0 AND committed_item_units >= 0 AND consumed_item_units >= 0 AND"
            " held_item_units::bigint + committed_item_units + consumed_item_units"
            " <= max_item_units",
            name="ck_capacity_window_item_units",
        ),
        ExcludeConstraint(
            ("store_id", "="),
            (text("tstzrange(starts_at, ends_at, '[)')"), "&&"),
            ops={"store_id": "public.gist_uuid_ops"},
            name="ex_capacity_window_period",
        ),
    )

    id: Mapped[UUID] = mapped_column(primary_key=True, default=uuid4)
    policy_id: Mapped[UUID]
    store_id: Mapped[UUID]
    starts_at: Mapped[datetime] = mapped_column(DateTime(timezone=True))
    ends_at: Mapped[datetime] = mapped_column(DateTime(timezone=True))
    max_orders: Mapped[int]
    max_item_units: Mapped[int]
    held_orders: Mapped[int] = mapped_column(server_default="0")
    committed_orders: Mapped[int] = mapped_column(server_default="0")
    consumed_orders: Mapped[int] = mapped_column(server_default="0")
    held_item_units: Mapped[int] = mapped_column(server_default="0")
    committed_item_units: Mapped[int] = mapped_column(server_default="0")
    consumed_item_units: Mapped[int] = mapped_column(server_default="0")
    status: Mapped[str] = mapped_column(String(9), server_default="OPEN")
    revision: Mapped[int] = mapped_column(server_default="1")
    created_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), server_default=func.now())


class CapacityAllocation(Base):
    __tablename__ = "capacity_allocations"
    __table_args__ = (
        ForeignKeyConstraint(["order_id", "store_id"], ["orders.id", "orders.store_id"]),
        ForeignKeyConstraint(
            ["window_id", "store_id"], ["capacity_windows.id", "capacity_windows.store_id"]
        ),
        CheckConstraint(
            "orders > 0 AND item_units > 0 AND"
            " ((state IN ('HELD','COMMITTED','CONSUMED') AND released_at IS NULL) OR"
            " (state = 'RELEASED' AND released_at IS NOT NULL))",
            name="ck_capacity_allocation_state",
        ),
        Index("ix_capacity_allocation_window", "window_id"),
        Index(
            "uq_capacity_allocation_live_order",
            "order_id",
            unique=True,
            postgresql_where=text("state <> 'RELEASED'"),
        ),
    )
    id: Mapped[UUID] = mapped_column(primary_key=True, default=uuid4)
    order_id: Mapped[UUID]
    store_id: Mapped[UUID]
    window_id: Mapped[UUID]
    orders: Mapped[int]
    item_units: Mapped[int]
    state: Mapped[str] = mapped_column(String(12), server_default="HELD")
    created_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), server_default=func.now())
    released_at: Mapped[datetime | None] = mapped_column(DateTime(timezone=True))
