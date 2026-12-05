from datetime import datetime
from uuid import UUID, uuid4

from sqlalchemy import (
    CheckConstraint,
    DateTime,
    ForeignKey,
    ForeignKeyConstraint,
    String,
    UniqueConstraint,
    func,
)
from sqlalchemy.orm import Mapped, mapped_column

from app.db.base import Base

EVIDENCE_CATEGORIES = (
    "LABEL",
    "PRODUCT_IMAGE",
    "PRODUCT",
    "LOT",
    "INVOICE",
    "FRONT",
    "BACK",
    "INGREDIENTS",
    "NUTRITION",
    "ALLERGEN",
    "REGULATORY",
    "BATCH_MANUFACTURE",
    "EXPIRY",
    "PRINTED_MRP",
    "PURCHASE",
)


class EvidenceObject(Base):
    __tablename__ = "evidence_objects"
    __table_args__ = (
        UniqueConstraint("id", "store_id", name="uq_evidence_object_store"),
        CheckConstraint("size_bytes > 0", name="ck_evidence_size"),
        CheckConstraint(
            f"category IN {EVIDENCE_CATEGORIES}",
            name="ck_evidence_category",
        ),
    )

    id: Mapped[UUID] = mapped_column(primary_key=True, default=uuid4)
    store_id: Mapped[UUID] = mapped_column(ForeignKey("stores.id"), index=True)
    uploaded_by: Mapped[UUID] = mapped_column(ForeignKey("users.id"))
    category: Mapped[str] = mapped_column(String(24))
    object_key: Mapped[str] = mapped_column(String(256), unique=True)
    content_type: Mapped[str] = mapped_column(String(64))
    size_bytes: Mapped[int]
    checksum_sha256: Mapped[str] = mapped_column(String(64))
    created_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), server_default=func.now())


class EvidenceBundle(Base):
    __tablename__ = "evidence_bundles"
    __table_args__ = (UniqueConstraint("id", "store_id", name="uq_evidence_bundle_store"),)

    id: Mapped[UUID] = mapped_column(primary_key=True, default=uuid4)
    store_id: Mapped[UUID] = mapped_column(ForeignKey("stores.id"))


class EvidenceBundleItem(Base):
    __tablename__ = "evidence_bundle_items"
    __table_args__ = (
        ForeignKeyConstraint(
            ["bundle_id", "store_id"], ["evidence_bundles.id", "evidence_bundles.store_id"]
        ),
        ForeignKeyConstraint(
            ["evidence_id", "store_id"], ["evidence_objects.id", "evidence_objects.store_id"]
        ),
    )

    bundle_id: Mapped[UUID] = mapped_column(primary_key=True)
    evidence_id: Mapped[UUID] = mapped_column(primary_key=True)
    store_id: Mapped[UUID]
