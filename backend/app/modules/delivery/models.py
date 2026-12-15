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


class DeliveryTask(Base):
    __tablename__ = "delivery_tasks"
    __table_args__ = (
        ForeignKeyConstraint(["order_id", "store_id"], ["orders.id", "orders.store_id"]),
        CheckConstraint(
            "state IN ('QUEUED','ASSIGNED','ACCEPTED','OUT_FOR_DELIVERY','DELIVERY_FAILED',"
            "'DELIVERED','CLOSED')",
            name="ck_delivery_task_state",
        ),
        Index("ix_delivery_task_store_state", "store_id", "state", "id"),
    )

    id: Mapped[UUID] = mapped_column(primary_key=True, default=uuid4)
    order_id: Mapped[UUID] = mapped_column(unique=True)
    store_id: Mapped[UUID]
    rider_id: Mapped[UUID | None] = mapped_column(ForeignKey("users.id"))
    state: Mapped[str] = mapped_column(String(20), server_default="QUEUED")
    created_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), server_default=func.now())


class RiderAssignmentEvent(Base):
    __tablename__ = "rider_assignment_events"
    __table_args__ = (
        Index("ix_rider_assignment_task", "task_id"),
        UniqueConstraint("task_id", "request_id", "action", name="uq_rider_assignment_request"),
    )

    id: Mapped[UUID] = mapped_column(primary_key=True, default=uuid4)
    task_id: Mapped[UUID] = mapped_column(ForeignKey("delivery_tasks.id"))
    rider_id: Mapped[UUID] = mapped_column(ForeignKey("users.id"))
    actor_id: Mapped[UUID | None] = mapped_column(ForeignKey("users.id"))
    request_id: Mapped[UUID]
    action: Mapped[str] = mapped_column(String(16))
    created_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), server_default=func.now())


class DeliveryAttempt(Base):
    __tablename__ = "delivery_attempts"
    __table_args__ = (
        UniqueConstraint("task_id", "number", name="uq_delivery_attempt_number"),
        CheckConstraint(
            "number > 0 AND state IN ('ACCEPTED','OUT_FOR_DELIVERY','DELIVERED',"
            "'FAILED','CANCELLED')",
            name="ck_delivery_attempt_state",
        ),
        Index(
            "uq_delivery_attempt_active",
            "task_id",
            unique=True,
            postgresql_where=text("state IN ('ACCEPTED','OUT_FOR_DELIVERY')"),
        ),
    )

    id: Mapped[UUID] = mapped_column(primary_key=True, default=uuid4)
    task_id: Mapped[UUID] = mapped_column(ForeignKey("delivery_tasks.id"))
    rider_id: Mapped[UUID] = mapped_column(ForeignKey("users.id"))
    number: Mapped[int]
    state: Mapped[str] = mapped_column(String(20), server_default="ACCEPTED")
    created_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), server_default=func.now())
    dispatched_at: Mapped[datetime | None] = mapped_column(DateTime(timezone=True))
    completed_at: Mapped[datetime | None] = mapped_column(DateTime(timezone=True))
    failure_reason: Mapped[str | None] = mapped_column(String(32))


class DispatchBagScan(Base):
    __tablename__ = "dispatch_bag_scans"

    attempt_id: Mapped[UUID] = mapped_column(ForeignKey("delivery_attempts.id"), primary_key=True)
    bag_id: Mapped[UUID] = mapped_column(ForeignKey("order_bags.id"), primary_key=True)
    request_id: Mapped[UUID]
    scanned_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), server_default=func.now())


class DispatchLine(Base):
    __tablename__ = "dispatch_lines"
    __table_args__ = (CheckConstraint("quantity > 0", name="ck_dispatch_line_quantity"),)

    pick_scan_id: Mapped[UUID] = mapped_column(ForeignKey("pick_scans.id"), primary_key=True)
    attempt_id: Mapped[UUID] = mapped_column(ForeignKey("delivery_attempts.id"), index=True)
    movement_id: Mapped[UUID] = mapped_column(ForeignKey("stock_movements.id"), unique=True)
    quantity: Mapped[int]
    created_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), server_default=func.now())
