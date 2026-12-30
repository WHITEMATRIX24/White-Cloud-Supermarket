from datetime import date, datetime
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
    false,
    func,
    true,
)
from sqlalchemy.orm import Mapped, mapped_column

from app.db.base import Base

_BUCKET_EQUATION = (
    "physical_on_hand = sellable_on_hand + picked_for_orders + blocked_on_hand"
    " AND blocked_on_hand >= 0 AND picked_for_orders >= 0"
    " AND reserved >= 0 AND reserved <= sellable_on_hand"
)


class StockBuckets:
    physical_on_hand: Mapped[int] = mapped_column(BigInteger, server_default="0")
    sellable_on_hand: Mapped[int] = mapped_column(BigInteger, server_default="0")
    reserved: Mapped[int] = mapped_column(BigInteger, server_default="0")
    picked_for_orders: Mapped[int] = mapped_column(BigInteger, server_default="0")
    blocked_on_hand: Mapped[int] = mapped_column(BigInteger, server_default="0")


class Bin(Base):
    __tablename__ = "bins"
    __table_args__ = (
        UniqueConstraint("store_id", "code", name="uq_bins_store_code"),
        UniqueConstraint("id", "store_id", name="uq_bins_id_store"),
    )

    id: Mapped[UUID] = mapped_column(primary_key=True, default=uuid4)
    store_id: Mapped[UUID] = mapped_column(ForeignKey("stores.id"))
    code: Mapped[str] = mapped_column(String(64))
    is_active: Mapped[bool] = mapped_column(server_default=true())


class StockReceipt(Base):
    __tablename__ = "stock_receipts"
    __table_args__ = (
        UniqueConstraint("store_id", "client_event_id", name="uq_stock_receipts_client_event"),
        UniqueConstraint("id", "store_id", name="uq_stock_receipts_id_store"),
    )

    id: Mapped[UUID] = mapped_column(primary_key=True, default=uuid4)
    store_id: Mapped[UUID] = mapped_column(ForeignKey("stores.id"))
    supplier_id: Mapped[UUID] = mapped_column(ForeignKey("suppliers.id"))
    received_by: Mapped[UUID] = mapped_column(ForeignKey("users.id"))
    supplier_invoice_ref: Mapped[str | None] = mapped_column(String(120))
    client_event_id: Mapped[UUID]
    request_fingerprint: Mapped[str] = mapped_column(String(64))
    received_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True), server_default=func.now()
    )


class StoreInventory(StockBuckets, Base):
    __tablename__ = "store_inventory"
    __table_args__ = (CheckConstraint(_BUCKET_EQUATION, name="ck_store_inventory_buckets"),)

    store_id: Mapped[UUID] = mapped_column(ForeignKey("stores.id"), primary_key=True)
    sku_id: Mapped[UUID] = mapped_column(ForeignKey("skus.id"), primary_key=True)
    version: Mapped[int] = mapped_column(BigInteger, server_default="1")


class AssemblyBatch(Base):
    __tablename__ = "assembly_batches"
    __table_args__ = (
        UniqueConstraint("id", "store_id", name="uq_assembly_store"),
        CheckConstraint("quantity > 0", name="ck_assembly_quantity"),
    )
    id: Mapped[UUID] = mapped_column(primary_key=True, default=uuid4)
    store_id: Mapped[UUID] = mapped_column(ForeignKey("stores.id"))
    actor_id: Mapped[UUID] = mapped_column(ForeignKey("users.id"))
    quantity: Mapped[int]
    reversed_at: Mapped[datetime | None] = mapped_column(DateTime(timezone=True))
    created_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), server_default=func.now())


class Lot(StockBuckets, Base):
    __tablename__ = "lots"
    __table_args__ = (
        CheckConstraint(_BUCKET_EQUATION, name="ck_lots_buckets"),
        CheckConstraint("manufactured_on <= expires_on", name="ck_lots_date_order"),
        CheckConstraint("pack_mrp_paise >= 0", name="ck_lots_pack_mrp"),
        CheckConstraint("line_number > 0", name="ck_lots_receipt_line"),
        CheckConstraint(
            "(stock_receipt_id IS NULL) <> (assembly_id IS NULL)", name="ck_lot_origin"
        ),
        ForeignKeyConstraint(
            ["assembly_id", "store_id"], ["assembly_batches.id", "assembly_batches.store_id"]
        ),
        UniqueConstraint("assembly_id", name="uq_lot_assembly"),
        CheckConstraint(
            "blocked_cause IN ('NONE', 'RECEIVING', 'AUTHENTICITY_HOLD', 'DAMAGE',"
            " 'EXPIRY', 'OTHER', 'UNCLASSIFIED', 'SHORT_SHELF_LIFE',"
            " 'MISSING_EXPIRY', 'RECALL', 'RETURNED', 'MIXED', 'RECOVERY')",
            name="ck_lots_blocked_cause",
        ),
        CheckConstraint(
            "blocked_on_hand = 0 OR blocked_cause <> 'NONE'", name="ck_lots_blocked_cause_present"
        ),
        CheckConstraint(
            "status IN ('PENDING', 'LIVE', 'HELD', 'EXPIRED', 'REJECTED')", name="ck_lots_status"
        ),
        UniqueConstraint("stock_receipt_id", "line_number", name="uq_lots_receipt_line"),
        UniqueConstraint("id", "store_id", "product_version_id", name="uq_lots_auth_scope"),
        UniqueConstraint("id", "store_id", name="uq_lots_id_store"),
        UniqueConstraint(
            "id", "store_id", "sku_id", "product_version_id", name="uq_lot_allocation_scope"
        ),
        Index("ix_lots_store_version", "store_id", "product_version_id"),
        Index("ix_lots_store_expiry", "store_id", "expires_on", "id"),
        Index("ix_lots_store_sku", "store_id", "sku_id", "id"),
        ForeignKeyConstraint(
            ["stock_receipt_id", "store_id"], ["stock_receipts.id", "stock_receipts.store_id"]
        ),
        ForeignKeyConstraint(["bin_id", "store_id"], ["bins.id", "bins.store_id"]),
        ForeignKeyConstraint(
            ["store_id", "sku_id"], ["store_inventory.store_id", "store_inventory.sku_id"]
        ),
        ForeignKeyConstraint(
            ["product_version_id", "sku_id"], ["product_versions.id", "product_versions.sku_id"]
        ),
        ForeignKeyConstraint(
            ["label_version_id", "sku_id"],
            ["product_label_versions.id", "product_label_versions.sku_id"],
        ),
    )

    id: Mapped[UUID] = mapped_column(primary_key=True, default=uuid4)
    stock_receipt_id: Mapped[UUID | None]
    assembly_id: Mapped[UUID | None]
    line_number: Mapped[int]
    store_id: Mapped[UUID]
    sku_id: Mapped[UUID]
    bin_id: Mapped[UUID]
    product_version_id: Mapped[UUID]
    label_version_id: Mapped[UUID]
    batch_no: Mapped[str] = mapped_column(String(100))
    manufactured_on: Mapped[date | None]
    expires_on: Mapped[date | None]
    pack_mrp_paise: Mapped[int] = mapped_column(BigInteger)
    status: Mapped[str] = mapped_column(String(16), server_default="PENDING")
    blocked_cause: Mapped[str] = mapped_column(String(24), server_default="UNCLASSIFIED")
    safety_hold: Mapped[bool] = mapped_column(server_default=false())


class AssemblyInput(Base):
    __tablename__ = "assembly_inputs"
    __table_args__ = (
        ForeignKeyConstraint(
            ["lot_id", "bin_id", "store_id"],
            ["lot_bin_balances.lot_id", "lot_bin_balances.bin_id", "lot_bin_balances.store_id"],
        ),
        ForeignKeyConstraint(
            ["assembly_id", "store_id"], ["assembly_batches.id", "assembly_batches.store_id"]
        ),
        CheckConstraint("quantity > 0", name="ck_assembly_input_quantity"),
    )
    assembly_id: Mapped[UUID] = mapped_column(primary_key=True)
    lot_id: Mapped[UUID] = mapped_column(primary_key=True)
    bin_id: Mapped[UUID] = mapped_column(primary_key=True)
    store_id: Mapped[UUID]
    quantity: Mapped[int]


class StockMovement(Base):
    __tablename__ = "stock_movements"
    __table_args__ = (
        UniqueConstraint("operation_id", "sequence", name="uq_stock_movements_operation_sequence"),
        CheckConstraint(
            "physical_delta = sellable_delta + picked_delta + blocked_delta",
            name="ck_stock_movement_deltas",
        ),
    )

    id: Mapped[UUID] = mapped_column(primary_key=True, default=uuid4)
    lot_id: Mapped[UUID] = mapped_column(ForeignKey("lots.id"), index=True)
    operation_id: Mapped[UUID]
    sequence: Mapped[int]
    actor_user_id: Mapped[UUID | None] = mapped_column(ForeignKey("users.id"))
    kind: Mapped[str] = mapped_column(String(32))
    reason: Mapped[str] = mapped_column(String(80))
    occurred_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True), server_default=func.now()
    )
    physical_delta: Mapped[int] = mapped_column(BigInteger, server_default="0")
    sellable_delta: Mapped[int] = mapped_column(BigInteger, server_default="0")
    reserved_delta: Mapped[int] = mapped_column(BigInteger, server_default="0")
    picked_delta: Mapped[int] = mapped_column(BigInteger, server_default="0")
    blocked_delta: Mapped[int] = mapped_column(BigInteger, server_default="0")
