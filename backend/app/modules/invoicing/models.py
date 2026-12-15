from datetime import datetime
from uuid import UUID, uuid4

from sqlalchemy import (
    BigInteger,
    CheckConstraint,
    DateTime,
    ForeignKey,
    String,
    UniqueConstraint,
    func,
)
from sqlalchemy.dialects.postgresql import JSONB
from sqlalchemy.orm import Mapped, mapped_column

from app.db.base import Base


class InvoicePolicy(Base):
    __tablename__ = "invoice_document_policies"
    __table_args__ = (
        UniqueConstraint("store_id", "revision", name="uq_invoice_document_policy_revision"),
        CheckConstraint(
            "revision > 0 AND fiscal_start_month BETWEEN 1 AND 12"
            " AND invoice_series <> credit_series",
            name="ck_invoice_document_policy",
        ),
    )

    id: Mapped[UUID] = mapped_column(primary_key=True, default=uuid4)
    store_id: Mapped[UUID] = mapped_column(ForeignKey("stores.id"))
    revision: Mapped[int]
    registration_ref: Mapped[str] = mapped_column(String(120))
    gstin: Mapped[str] = mapped_column(String(15))
    billing_address: Mapped[str] = mapped_column(String(500))
    invoice_series: Mapped[str] = mapped_column(String(12))
    credit_series: Mapped[str] = mapped_column(String(12))
    fiscal_start_month: Mapped[int]
    approved_by: Mapped[UUID] = mapped_column(ForeignKey("users.id"))
    review_ref: Mapped[str] = mapped_column(String(120))
    created_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), server_default=func.now())


class DocumentSequence(Base):
    __tablename__ = "invoice_document_sequences"
    __table_args__ = (CheckConstraint("last_number > 0", name="ck_invoice_last_number"),)

    entity_id: Mapped[UUID] = mapped_column(ForeignKey("legal_entities.id"), primary_key=True)
    series: Mapped[str] = mapped_column(String(12), primary_key=True)
    fiscal_year: Mapped[int] = mapped_column(primary_key=True)
    last_number: Mapped[int]


class Invoice(Base):
    __tablename__ = "invoices"
    __table_args__ = (
        UniqueConstraint("entity_id", "number", name="uq_invoice_document_number"),
        CheckConstraint("total_paise >= 0", name="ck_invoice_total"),
    )

    id: Mapped[UUID] = mapped_column(primary_key=True, default=uuid4)
    order_id: Mapped[UUID] = mapped_column(ForeignKey("orders.id"), unique=True)
    store_id: Mapped[UUID] = mapped_column(ForeignKey("stores.id"), index=True)
    entity_id: Mapped[UUID] = mapped_column(ForeignKey("legal_entities.id"))
    policy_id: Mapped[UUID] = mapped_column(ForeignKey("invoice_document_policies.id"))
    number: Mapped[str] = mapped_column(String(32))
    issued_at: Mapped[datetime] = mapped_column(DateTime(timezone=True))
    issued_by: Mapped[UUID | None] = mapped_column(ForeignKey("users.id"))
    total_paise: Mapped[int] = mapped_column(BigInteger)
    seller_snapshot: Mapped[dict] = mapped_column(JSONB)
    address_snapshot: Mapped[dict] = mapped_column(JSONB)
    supply_snapshot: Mapped[dict] = mapped_column(JSONB)
    delivery_snapshot: Mapped[dict] = mapped_column(JSONB)
    payment_method: Mapped[str] = mapped_column(String(8))


class InvoiceLine(Base):
    __tablename__ = "invoice_lines"
    __table_args__ = (
        UniqueConstraint("invoice_id", "order_item_id", name="uq_invoice_order_item"),
        CheckConstraint("quantity > 0 AND gross_paise >= 0", name="ck_invoice_line_value"),
    )

    id: Mapped[UUID] = mapped_column(primary_key=True, default=uuid4)
    invoice_id: Mapped[UUID] = mapped_column(ForeignKey("invoices.id"))
    order_item_id: Mapped[UUID] = mapped_column(ForeignKey("order_items.id"))
    description: Mapped[str] = mapped_column(String(200))
    quantity: Mapped[int]
    unit_price_paise: Mapped[int] = mapped_column(BigInteger)
    gross_paise: Mapped[int] = mapped_column(BigInteger)
    tax_snapshot: Mapped[dict] = mapped_column(JSONB)


class CreditNote(Base):
    __tablename__ = "invoice_credit_notes"
    __table_args__ = (
        UniqueConstraint("entity_id", "number", name="uq_credit_note_document_number"),
        CheckConstraint(
            "amount_paise > 0 AND (refund_id IS NULL) <> (offline_refund_id IS NULL)",
            name="ck_credit_note_amount",
        ),
    )

    id: Mapped[UUID] = mapped_column(primary_key=True, default=uuid4)
    invoice_id: Mapped[UUID] = mapped_column(ForeignKey("invoices.id"), index=True)
    entity_id: Mapped[UUID] = mapped_column(ForeignKey("legal_entities.id"))
    refund_id: Mapped[UUID | None] = mapped_column(
        ForeignKey("payment_refund_requests.id"), unique=True
    )
    offline_refund_id: Mapped[UUID | None] = mapped_column(
        ForeignKey("support_offline_refunds.id"), unique=True
    )
    number: Mapped[str] = mapped_column(String(32))
    issued_by: Mapped[UUID] = mapped_column(ForeignKey("users.id"))
    issued_at: Mapped[datetime] = mapped_column(DateTime(timezone=True))
    amount_paise: Mapped[int] = mapped_column(BigInteger)
    reason: Mapped[str] = mapped_column(String(120))
    review_ref: Mapped[str] = mapped_column(String(120))
    delivery_adjustment: Mapped[dict] = mapped_column(JSONB)


class CreditLine(Base):
    __tablename__ = "invoice_credit_lines"
    __table_args__ = (CheckConstraint("quantity >= 0", name="ck_credit_note_line_quantity"),)

    credit_id: Mapped[UUID] = mapped_column(ForeignKey("invoice_credit_notes.id"), primary_key=True)
    invoice_line_id: Mapped[UUID] = mapped_column(ForeignKey("invoice_lines.id"), primary_key=True)
    quantity: Mapped[int]
    adjustment: Mapped[dict] = mapped_column(JSONB)
