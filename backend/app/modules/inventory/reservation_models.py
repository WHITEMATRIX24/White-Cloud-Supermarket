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


class Reservation(Base):
    __tablename__ = "reservations"
    __table_args__ = (
        ForeignKeyConstraint(["order_id", "store_id"], ["orders.id", "orders.store_id"]),
        UniqueConstraint("id", "order_id", "store_id", name="uq_reservation_scope"),
        UniqueConstraint("order_id", "generation", name="uq_reservation_generation"),
        CheckConstraint(
            "generation > 0 AND expires_at > created_at AND"
            " ((state IN ('ACTIVE','FIRM') AND closed_at IS NULL) OR"
            " (state IN ('RELEASED','EXPIRED','CLOSED') AND closed_at IS NOT NULL))",
            name="ck_reservation_state",
        ),
        Index(
            "uq_live_reservation_order",
            "order_id",
            unique=True,
            postgresql_where=text("state IN ('ACTIVE','FIRM')"),
        ),
    )
    id: Mapped[UUID] = mapped_column(primary_key=True, default=uuid4)
    order_id: Mapped[UUID]
    store_id: Mapped[UUID]
    generation: Mapped[int] = mapped_column(server_default="1")
    state: Mapped[str] = mapped_column(String(12), server_default="ACTIVE")
    created_at: Mapped[datetime] = mapped_column(DateTime(timezone=True))
    expires_at: Mapped[datetime] = mapped_column(DateTime(timezone=True))
    closed_at: Mapped[datetime | None] = mapped_column(DateTime(timezone=True))


class ReservationLine(Base):
    __tablename__ = "reservation_lines"
    __table_args__ = (
        ForeignKeyConstraint(
            ["reservation_id", "order_id", "store_id"],
            ["reservations.id", "reservations.order_id", "reservations.store_id"],
        ),
        ForeignKeyConstraint(
            ["order_item_id", "order_id", "store_id", "sku_id", "product_version_id"],
            [
                "order_items.id",
                "order_items.order_id",
                "order_items.store_id",
                "order_items.sku_id",
                "order_items.product_version_id",
            ],
        ),
        UniqueConstraint("reservation_id", "order_item_id", name="uq_reservation_line_item"),
        UniqueConstraint(
            "id", "store_id", "sku_id", "product_version_id", name="uq_reservation_line_scope"
        ),
        CheckConstraint("quantity > 0", name="ck_reservation_line_units"),
    )
    id: Mapped[UUID] = mapped_column(primary_key=True, default=uuid4)
    reservation_id: Mapped[UUID]
    order_item_id: Mapped[UUID]
    order_id: Mapped[UUID]
    store_id: Mapped[UUID]
    sku_id: Mapped[UUID]
    product_version_id: Mapped[UUID]
    quantity: Mapped[int]


class ReservationAllocation(Base):
    __tablename__ = "reservation_allocations"
    __table_args__ = (
        ForeignKeyConstraint(
            ["line_id", "store_id", "sku_id", "product_version_id"],
            [
                "reservation_lines.id",
                "reservation_lines.store_id",
                "reservation_lines.sku_id",
                "reservation_lines.product_version_id",
            ],
        ),
        ForeignKeyConstraint(
            ["lot_id", "store_id", "sku_id", "product_version_id"],
            ["lots.id", "lots.store_id", "lots.sku_id", "lots.product_version_id"],
        ),
        ForeignKeyConstraint(
            ["lot_id", "bin_id", "store_id"],
            ["lot_bin_balances.lot_id", "lot_bin_balances.bin_id", "lot_bin_balances.store_id"],
        ),
        CheckConstraint(
            "allocated > 0 AND released >= 0 AND picked >= 0 AND released + picked <= allocated",
            name="ck_reservation_allocation_units",
        ),
        Index("ix_reservation_allocation_line", "line_id"),
        Index(
            "ix_reserved_lot_bin",
            "lot_id",
            "bin_id",
            postgresql_where=text("allocated > released + picked"),
        ),
    )
    id: Mapped[UUID] = mapped_column(primary_key=True, default=uuid4)
    line_id: Mapped[UUID]
    store_id: Mapped[UUID]
    sku_id: Mapped[UUID]
    product_version_id: Mapped[UUID]
    lot_id: Mapped[UUID]
    bin_id: Mapped[UUID]
    allocated: Mapped[int]
    released: Mapped[int] = mapped_column(server_default="0")
    picked: Mapped[int] = mapped_column(server_default="0")
    movement_id: Mapped[UUID] = mapped_column(ForeignKey("stock_movements.id"))
    created_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), server_default=func.now())

    @property
    def remaining(self) -> int:
        return self.allocated - self.released - self.picked
