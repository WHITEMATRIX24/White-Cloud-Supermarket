from datetime import datetime
from uuid import UUID, uuid4

from sqlalchemy import (
    BigInteger,
    CheckConstraint,
    DateTime,
    ForeignKey,
    ForeignKeyConstraint,
    String,
    Uuid,
    func,
)
from sqlalchemy.orm import Mapped, mapped_column

from app.db.base import Base


class ReturnReceipt(Base):
    __tablename__ = "delivery_return_receipts"

    id: Mapped[UUID] = mapped_column(primary_key=True, default=uuid4)
    task_id: Mapped[UUID] = mapped_column(ForeignKey("delivery_tasks.id"), index=True)
    bag_id: Mapped[UUID] = mapped_column(ForeignKey("order_bags.id"), unique=True)
    bin_id: Mapped[UUID] = mapped_column(ForeignKey("bins.id"))
    received_by: Mapped[UUID] = mapped_column(ForeignKey("users.id"))
    request_id: Mapped[UUID]
    received_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True), server_default=func.now()
    )


class ReturnReceiptItem(Base):
    __tablename__ = "delivery_return_receipt_items"
    __table_args__ = (
        CheckConstraint(
            "expected > 0 AND received BETWEEN 0 AND expected AND"
            " ((received = 0 AND movement_id IS NULL)"
            " OR (received > 0 AND movement_id IS NOT NULL))",
            name="ck_return_receipt_item_units",
        ),
    )

    receipt_id: Mapped[UUID] = mapped_column(
        ForeignKey("delivery_return_receipts.id"), primary_key=True
    )
    pick_scan_id: Mapped[UUID] = mapped_column(
        ForeignKey("dispatch_lines.pick_scan_id"), primary_key=True
    )
    expected: Mapped[int]
    received: Mapped[int]
    movement_id: Mapped[UUID | None] = mapped_column(ForeignKey("stock_movements.id"), unique=True)


class ReturnDisposition(Base):
    __tablename__ = "delivery_return_dispositions"
    __table_args__ = (
        ForeignKeyConstraint(
            ["receipt_id", "pick_scan_id"],
            [
                "delivery_return_receipt_items.receipt_id",
                "delivery_return_receipt_items.pick_scan_id",
            ],
        ),
        CheckConstraint(
            "decision IN ('KEEP_BLOCKED','SELLABLE','MISSING_REVIEWED')",
            name="ck_return_disposition_decision",
        ),
    )

    receipt_id: Mapped[UUID] = mapped_column(primary_key=True)
    pick_scan_id: Mapped[UUID] = mapped_column(primary_key=True)
    actor_id: Mapped[UUID] = mapped_column(ForeignKey("users.id"))
    decision: Mapped[str] = mapped_column(String(24))
    request_id: Mapped[UUID]
    moved_id: Mapped[UUID | None] = mapped_column(ForeignKey("stock_movements.id"), unique=True)
    decided_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), server_default=func.now())


class CashSettlement(Base):
    __tablename__ = "rider_cash_settlements"
    __table_args__ = (
        CheckConstraint(
            "expected_paise > 0 AND received_paise >= 0 AND"
            " state IN ('VERIFIED','VARIANCE','VARIANCE_RESOLVED')",
            name="ck_rider_cash_settlement_state",
        ),
    )

    id: Mapped[UUID] = mapped_column(primary_key=True, default=uuid4)
    store_id: Mapped[UUID] = mapped_column(ForeignKey("stores.id"), index=True)
    rider_id: Mapped[UUID] = mapped_column(ForeignKey("users.id"))
    received_by: Mapped[UUID] = mapped_column(ForeignKey("users.id"))
    expected_paise: Mapped[int] = mapped_column(BigInteger)
    received_paise: Mapped[int] = mapped_column(BigInteger)
    state: Mapped[str] = mapped_column(String(20))
    reviewed_by: Mapped[UUID | None] = mapped_column(ForeignKey("users.id"))
    review_reason: Mapped[str | None] = mapped_column(String(500))
    reviewed_at: Mapped[datetime | None] = mapped_column(DateTime(timezone=True))
    received_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True), server_default=func.now()
    )

    @property
    def variance_paise(self) -> int:
        return self.received_paise - self.expected_paise


class CashSettlementItem(Base):
    __tablename__ = "rider_cash_settlement_items"

    order_id: Mapped[UUID] = mapped_column(
        Uuid, ForeignKey("delivery_door_payments.order_id"), primary_key=True
    )
    settlement_id: Mapped[UUID] = mapped_column(ForeignKey("rider_cash_settlements.id"), index=True)
