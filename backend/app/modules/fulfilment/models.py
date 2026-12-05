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
)
from sqlalchemy.orm import Mapped, mapped_column

from app.db.base import Base


class PickTask(Base):
    __tablename__ = "pick_tasks"
    __table_args__ = (
        ForeignKeyConstraint(["order_id", "store_id"], ["orders.id", "orders.store_id"]),
        CheckConstraint(
            "state IN ('QUEUED','ASSIGNED','PICKING','PACKED','CANCELLED')",
            name="ck_pick_task_state",
        ),
        Index("ix_pick_task_store_state", "store_id", "state", "id"),
    )
    id: Mapped[UUID] = mapped_column(primary_key=True, default=uuid4)
    order_id: Mapped[UUID] = mapped_column(unique=True)
    store_id: Mapped[UUID]
    picker_id: Mapped[UUID | None] = mapped_column(ForeignKey("users.id"))
    state: Mapped[str] = mapped_column(String(12), server_default="QUEUED")
    created_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), server_default=func.now())


class PickTaskItem(Base):
    __tablename__ = "pick_task_items"
    __table_args__ = (
        UniqueConstraint("task_id", "order_item_id", name="uq_pick_task_order_item"),
        CheckConstraint("quantity > 0", name="ck_pick_task_item_quantity"),
    )
    id: Mapped[UUID] = mapped_column(primary_key=True, default=uuid4)
    task_id: Mapped[UUID] = mapped_column(ForeignKey("pick_tasks.id"))
    order_item_id: Mapped[UUID] = mapped_column(ForeignKey("order_items.id"))
    quantity: Mapped[int]


class PickScan(Base):
    __tablename__ = "pick_scans"
    __table_args__ = (
        UniqueConstraint("task_id", "scan_ref", name="uq_pick_scan_reference"),
        CheckConstraint(
            "quantity > 0 AND unpicked >= 0 AND dispatched >= 0"
            " AND unpicked + dispatched <= quantity",
            name="ck_pick_scan_custody",
        ),
        Index("ix_pick_scan_allocation", "allocation_id"),
    )
    id: Mapped[UUID] = mapped_column(primary_key=True, default=uuid4)
    task_id: Mapped[UUID] = mapped_column(ForeignKey("pick_tasks.id"))
    task_item_id: Mapped[UUID] = mapped_column(ForeignKey("pick_task_items.id"))
    allocation_id: Mapped[UUID] = mapped_column(ForeignKey("reservation_allocations.id"))
    movement_id: Mapped[UUID] = mapped_column(ForeignKey("stock_movements.id"), unique=True)
    picker_id: Mapped[UUID] = mapped_column(ForeignKey("users.id"))
    scan_ref: Mapped[UUID]
    quantity: Mapped[int]
    unpicked: Mapped[int] = mapped_column(server_default="0")
    dispatched: Mapped[int] = mapped_column(server_default="0")
    created_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), server_default=func.now())

    @property
    def in_custody(self) -> int:
        return self.quantity - self.unpicked - self.dispatched


class OrderBag(Base):
    __tablename__ = "order_bags"
    __table_args__ = (
        CheckConstraint(
            "state IN ('OPEN','SEALED','VOIDED','DISPATCHED')", name="ck_order_bag_state"
        ),
    )
    id: Mapped[UUID] = mapped_column(primary_key=True, default=uuid4)
    task_id: Mapped[UUID] = mapped_column(ForeignKey("pick_tasks.id"), index=True)
    label_code: Mapped[str] = mapped_column(String(48), unique=True)
    state: Mapped[str] = mapped_column(String(12), server_default="OPEN")
    created_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), server_default=func.now())


class BagItem(Base):
    __tablename__ = "order_bag_items"
    __table_args__ = (CheckConstraint("quantity > 0", name="ck_order_bag_item_quantity"),)
    bag_id: Mapped[UUID] = mapped_column(ForeignKey("order_bags.id"), primary_key=True)
    pick_scan_id: Mapped[UUID] = mapped_column(ForeignKey("pick_scans.id"), primary_key=True)
    quantity: Mapped[int]


class BagEvent(Base):
    __tablename__ = "order_bag_events"
    __table_args__ = (
        UniqueConstraint("bag_id", "request_id", "action", name="uq_order_bag_event_request"),
        Index("ix_order_bag_event_bag", "bag_id"),
    )
    id: Mapped[UUID] = mapped_column(primary_key=True, default=uuid4)
    bag_id: Mapped[UUID] = mapped_column(ForeignKey("order_bags.id"))
    actor_id: Mapped[UUID] = mapped_column(ForeignKey("users.id"))
    request_id: Mapped[UUID]
    action: Mapped[str] = mapped_column(String(24))
    created_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), server_default=func.now())


class ShortPick(Base):
    __tablename__ = "short_pick_reports"
    __table_args__ = (
        UniqueConstraint("task_id", "scan_ref", name="uq_short_pick_reference"),
        CheckConstraint(
            "missing > 0 AND still_unallocated BETWEEN 0 AND missing"
            " AND state IN ('UNRESOLVED','REALLOCATED','CANCELLED')",
            name="ck_short_pick_quantity_state",
        ),
    )
    id: Mapped[UUID] = mapped_column(primary_key=True, default=uuid4)
    task_id: Mapped[UUID] = mapped_column(ForeignKey("pick_tasks.id"), index=True)
    allocation_id: Mapped[UUID] = mapped_column(ForeignKey("reservation_allocations.id"))
    reported_by: Mapped[UUID] = mapped_column(ForeignKey("users.id"))
    scan_ref: Mapped[UUID]
    reason: Mapped[str] = mapped_column(String(24))
    missing: Mapped[int]
    still_unallocated: Mapped[int]
    state: Mapped[str] = mapped_column(String(16))
    decided_by: Mapped[UUID | None] = mapped_column(ForeignKey("users.id"))
    decided_at: Mapped[datetime | None] = mapped_column(DateTime(timezone=True))


class UnpickTask(Base):
    __tablename__ = "unpick_tasks"
    __table_args__ = (
        CheckConstraint("quantity > 0", name="ck_unpick_quantity"),
        CheckConstraint("reason IN ('CANCELLATION','SAFETY_HOLD')", name="ck_unpick_reason"),
    )

    id: Mapped[UUID] = mapped_column(primary_key=True, default=uuid4)
    pick_task_id: Mapped[UUID] = mapped_column(ForeignKey("pick_tasks.id"), index=True)
    scan_id: Mapped[UUID] = mapped_column(ForeignKey("pick_scans.id"), unique=True)
    quantity: Mapped[int]
    reason: Mapped[str] = mapped_column(String(16))
    movement_id: Mapped[UUID | None] = mapped_column(ForeignKey("stock_movements.id"), unique=True)
    finished_by: Mapped[UUID | None] = mapped_column(ForeignKey("users.id"))
    finished_at: Mapped[datetime | None] = mapped_column(DateTime(timezone=True))


class FulfilmentAdjustment(Base):
    __tablename__ = "order_fulfilment_adjustments"
    __table_args__ = (
        CheckConstraint("amount_paise >= 0", name="ck_fulfilment_adjustment_amount"),
        UniqueConstraint("order_id", "request_id", name="uq_fulfilment_adjustment_request"),
    )

    id: Mapped[UUID] = mapped_column(primary_key=True, default=uuid4)
    order_id: Mapped[UUID] = mapped_column(ForeignKey("orders.id"))
    order_item_id: Mapped[UUID | None] = mapped_column(ForeignKey("order_items.id"))
    quantity: Mapped[int]
    amount_paise: Mapped[int] = mapped_column(BigInteger)
    reason: Mapped[str] = mapped_column(String(24))
    request_id: Mapped[UUID]
    actor_id: Mapped[UUID] = mapped_column(ForeignKey("users.id"))
    created_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), server_default=func.now())
