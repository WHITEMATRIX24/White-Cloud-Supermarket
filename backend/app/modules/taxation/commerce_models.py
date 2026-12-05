from datetime import datetime
from uuid import UUID, uuid4

from sqlalchemy import CheckConstraint, DateTime, ForeignKey, String, UniqueConstraint, func, text
from sqlalchemy.dialects.postgresql import JSONB, ExcludeConstraint
from sqlalchemy.orm import Mapped, mapped_column

from app.db.base import Base


class ProductTaxProfile(Base):
    __tablename__ = "product_tax_profiles"
    __table_args__ = (
        UniqueConstraint("classification_id", "revision", name="uq_product_tax_revision"),
        CheckConstraint("cess_bps BETWEEN 0 AND 10000", name="ck_product_tax_cess"),
        CheckConstraint(
            "hsn ~ '^[0-9]{4,8}$' AND cgst_bps BETWEEN 0 AND 10000"
            " AND sgst_bps BETWEEN 0 AND 10000 AND cgst_bps + sgst_bps <= 10000"
            " AND igst_bps BETWEEN 0 AND 10000 AND starts_at < ends_at AND revision > 0",
            name="ck_product_tax_profile",
        ),
        ExcludeConstraint(
            ("classification_id", "="),
            (text("tstzrange(starts_at, ends_at, '[)')"), "&&"),
            ops={"classification_id": "public.gist_uuid_ops"},
            name="ex_product_tax_period",
        ),
    )
    id: Mapped[UUID] = mapped_column(primary_key=True, default=uuid4)
    classification_id: Mapped[UUID] = mapped_column(ForeignKey("tax_classifications.id"))
    hsn: Mapped[str] = mapped_column(String(8))
    cgst_bps: Mapped[int]
    sgst_bps: Mapped[int]
    igst_bps: Mapped[int]
    cess_bps: Mapped[int] = mapped_column(server_default="0")
    tax_inclusive: Mapped[bool]
    starts_at: Mapped[datetime] = mapped_column(DateTime(timezone=True))
    ends_at: Mapped[datetime] = mapped_column(DateTime(timezone=True))
    revision: Mapped[int]
    reviewed_by: Mapped[UUID] = mapped_column(ForeignKey("users.id"))
    review_reference: Mapped[str] = mapped_column(String(120))
    created_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), server_default=func.now())


class StoreTaxContext(Base):
    __tablename__ = "store_tax_contexts"
    __table_args__ = (
        UniqueConstraint("store_id", "revision", name="uq_store_tax_revision"),
        CheckConstraint(
            "starts_at < ends_at AND revision > 0"
            " AND delivery_central_share_bps BETWEEN 0 AND 10000"
            " AND jsonb_typeof(approved_postal_states) = 'object'"
            " AND approved_postal_states <> '{}'::jsonb",
            name="ck_store_tax_context",
        ),
        ExcludeConstraint(
            ("store_id", "="),
            (text("tstzrange(starts_at, ends_at, '[)')"), "&&"),
            ops={"store_id": "public.gist_uuid_ops"},
            name="ex_store_tax_period",
        ),
    )
    id: Mapped[UUID] = mapped_column(primary_key=True, default=uuid4)
    store_id: Mapped[UUID] = mapped_column(ForeignKey("stores.id"))
    origin_state: Mapped[str] = mapped_column(String(100))
    approved_postal_states: Mapped[dict[str, str]] = mapped_column(JSONB)
    seller_registration_ref: Mapped[str] = mapped_column(String(120))
    delivery_central_share_bps: Mapped[int]
    starts_at: Mapped[datetime] = mapped_column(DateTime(timezone=True))
    ends_at: Mapped[datetime] = mapped_column(DateTime(timezone=True))
    revision: Mapped[int]
    reviewed_by: Mapped[UUID] = mapped_column(ForeignKey("users.id"))
    review_reference: Mapped[str] = mapped_column(String(120))
    created_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), server_default=func.now())
