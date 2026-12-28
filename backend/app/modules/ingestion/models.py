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
)
from sqlalchemy.dialects.postgresql import JSONB
from sqlalchemy.orm import Mapped, mapped_column

from app.db.base import Base


class BarcodeLookup(Base):
    __tablename__ = "ingestion_barcode_lookups"
    __table_args__ = (UniqueConstraint("id", "store_id", name="uq_barcode_lookup_store"),)

    id: Mapped[UUID] = mapped_column(primary_key=True, default=uuid4)
    store_id: Mapped[UUID] = mapped_column(ForeignKey("stores.id"), index=True)
    actor_id: Mapped[UUID] = mapped_column(ForeignKey("users.id"))
    scheme: Mapped[str] = mapped_column(String(16))
    normalized_barcode: Mapped[str] = mapped_column(String(64))
    results: Mapped[list[dict]] = mapped_column(JSONB)
    request_id: Mapped[UUID]
    created_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), server_default=func.now())


class ProviderCache(Base):
    __tablename__ = "ingestion_provider_cache"

    key: Mapped[str] = mapped_column(String(64), primary_key=True)
    result: Mapped[dict] = mapped_column(JSONB)
    expires_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), index=True)


class SupplierCatalogueEntry(Base):
    __tablename__ = "ingestion_supplier_catalogue"
    __table_args__ = (
        UniqueConstraint(
            "store_id",
            "supplier_id",
            "scheme",
            "normalized_barcode",
            "purchase_ref",
            name="uq_ingestion_supplier_reference",
        ),
        Index("ix_ingestion_supplier_lookup", "store_id", "scheme", "normalized_barcode"),
    )

    id: Mapped[UUID] = mapped_column(primary_key=True, default=uuid4)
    store_id: Mapped[UUID] = mapped_column(ForeignKey("stores.id"))
    supplier_id: Mapped[UUID] = mapped_column(ForeignKey("suppliers.id"))
    scheme: Mapped[str] = mapped_column(String(16))
    normalized_barcode: Mapped[str] = mapped_column(String(64))
    purchase_ref: Mapped[str] = mapped_column(String(120))
    fields: Mapped[dict[str, object]] = mapped_column(JSONB)
    authorized: Mapped[bool] = mapped_column(server_default="false")
    updated_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), server_default=func.now())


class Draft(Base):
    __tablename__ = "ingestion_drafts"
    __table_args__ = (
        UniqueConstraint("id", "store_id", name="uq_ingestion_draft_store"),
        UniqueConstraint("store_id", "client_draft_id", name="uq_ingestion_client_draft"),
        ForeignKeyConstraint(
            ["lookup_id", "store_id"],
            ["ingestion_barcode_lookups.id", "ingestion_barcode_lookups.store_id"],
        ),
        ForeignKeyConstraint(
            ["candidate_version_id", "candidate_sku_id"],
            ["product_versions.id", "product_versions.sku_id"],
        ),
        ForeignKeyConstraint(
            ["submitted_version_id", "submitted_sku_id"],
            ["product_versions.id", "product_versions.sku_id"],
        ),
        CheckConstraint(
            "candidate_version_id IS NULL OR candidate_sku_id IS NOT NULL",
            name="ck_ingestion_candidate_scope",
        ),
        CheckConstraint(
            "revision > 0 AND trust_tier BETWEEN 1 AND 4", name="ck_ingestion_draft_counters"
        ),
        CheckConstraint(
            "state IN ('CAPTURE', 'REVIEW', 'CORRECTION', 'SUBMITTED', 'ABANDONED')",
            name="ck_ingestion_draft_state",
        ),
        CheckConstraint(
            "(state = 'SUBMITTED' AND submitted_version_id IS NOT NULL"
            " AND submitted_sku_id IS NOT NULL AND submitted_at IS NOT NULL)"
            " OR (state <> 'SUBMITTED' AND submitted_version_id IS NULL"
            " AND submitted_sku_id IS NULL AND submitted_at IS NULL)"
            " OR (state = 'ABANDONED' AND submitted_version_id IS NOT NULL"
            " AND submitted_sku_id IS NOT NULL AND submitted_at IS NOT NULL)",
            name="ck_ingestion_submission",
        ),
        Index("ix_ingestion_draft_review", "store_id", "state", "id"),
        Index("ix_draft_correction_source", "correction_source_id"),
    )

    id: Mapped[UUID] = mapped_column(primary_key=True, default=uuid4)
    store_id: Mapped[UUID] = mapped_column(ForeignKey("stores.id"))
    created_by: Mapped[UUID] = mapped_column(ForeignKey("users.id"))
    client_draft_id: Mapped[UUID]
    creation_fingerprint: Mapped[str] = mapped_column(String(64))
    scheme: Mapped[str] = mapped_column(String(16))
    normalized_barcode: Mapped[str] = mapped_column(String(64))
    lookup_id: Mapped[UUID | None]
    candidate_sku_id: Mapped[UUID | None] = mapped_column(ForeignKey("skus.id"))
    candidate_version_id: Mapped[UUID | None]
    supplier_id: Mapped[UUID | None] = mapped_column(ForeignKey("suppliers.id"))
    purchase_ref: Mapped[str | None] = mapped_column(String(120))
    state: Mapped[str] = mapped_column(String(16), server_default="CAPTURE")
    revision: Mapped[int] = mapped_column(server_default="1")
    trust_tier: Mapped[int] = mapped_column(server_default="4")
    trust_reasons: Mapped[list[str]] = mapped_column(JSONB)
    correction_source_id: Mapped[UUID | None] = mapped_column(ForeignKey("ingestion_drafts.id"))
    correction_decision_id: Mapped[UUID | None] = mapped_column(
        ForeignKey("product_data_decisions.id"), unique=True
    )
    correction_reason: Mapped[str | None] = mapped_column(String(500))
    submitted_sku_id: Mapped[UUID | None]
    submitted_version_id: Mapped[UUID | None]
    submitted_at: Mapped[datetime | None] = mapped_column(DateTime(timezone=True))
    created_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), server_default=func.now())
    updated_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), server_default=func.now())


class DraftEvidence(Base):
    __tablename__ = "ingestion_draft_evidence"
    __table_args__ = (
        ForeignKeyConstraint(
            ["draft_id", "store_id"], ["ingestion_drafts.id", "ingestion_drafts.store_id"]
        ),
        ForeignKeyConstraint(
            ["evidence_id", "store_id"], ["evidence_objects.id", "evidence_objects.store_id"]
        ),
    )

    draft_id: Mapped[UUID] = mapped_column(primary_key=True)
    evidence_id: Mapped[UUID] = mapped_column(primary_key=True)
    store_id: Mapped[UUID]
    actor_id: Mapped[UUID] = mapped_column(ForeignKey("users.id"))
    attached_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True), server_default=func.now()
    )


class Observation(Base):
    __tablename__ = "ingestion_observations"
    __table_args__ = (
        ForeignKeyConstraint(
            ["draft_id", "store_id"], ["ingestion_drafts.id", "ingestion_drafts.store_id"]
        ),
        ForeignKeyConstraint(
            ["draft_id", "evidence_id"],
            ["ingestion_draft_evidence.draft_id", "ingestion_draft_evidence.evidence_id"],
        ),
        UniqueConstraint("id", "draft_id", "field", name="uq_ingestion_observation_field"),
        ForeignKeyConstraint(
            ["extraction_id", "draft_id", "evidence_id"],
            [
                "ingestion_extraction_runs.id",
                "ingestion_extraction_runs.draft_id",
                "ingestion_extraction_runs.evidence_id",
            ],
        ),
        CheckConstraint(
            "(source = 'OCR') = (extraction_id IS NOT NULL AND evidence_id IS NOT NULL)",
            name="ck_ingestion_observation_extraction",
        ),
        CheckConstraint(
            "source IN ('APPROVED', 'PENDING', 'SUPPLIER', 'PROVIDER', 'OCR', 'STAFF')",
            name="ck_ingestion_observation_source",
        ),
        CheckConstraint("confidence BETWEEN 0 AND 100", name="ck_ingestion_observation_confidence"),
        Index("ix_ingestion_observation_draft_field", "draft_id", "field"),
    )

    id: Mapped[UUID] = mapped_column(primary_key=True, default=uuid4)
    draft_id: Mapped[UUID]
    store_id: Mapped[UUID]
    field: Mapped[str] = mapped_column(String(40))
    value: Mapped[object] = mapped_column(JSONB)
    source: Mapped[str] = mapped_column(String(16))
    provider: Mapped[str | None] = mapped_column(String(64))
    provider_reference: Mapped[str | None] = mapped_column(String(200))
    extraction_id: Mapped[UUID | None]
    evidence_id: Mapped[UUID | None]
    actor_id: Mapped[UUID | None] = mapped_column(ForeignKey("users.id"))
    confidence: Mapped[int | None]
    revision: Mapped[int]
    observed_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True), server_default=func.now()
    )


class Confirmation(Base):
    __tablename__ = "ingestion_confirmations"
    __table_args__ = (
        ForeignKeyConstraint(
            ["observation_id", "draft_id", "field"],
            [
                "ingestion_observations.id",
                "ingestion_observations.draft_id",
                "ingestion_observations.field",
            ],
        ),
        ForeignKeyConstraint(
            ["draft_id", "evidence_id"],
            ["ingestion_draft_evidence.draft_id", "ingestion_draft_evidence.evidence_id"],
        ),
        UniqueConstraint(
            "draft_id", "field", "revision", name="uq_ingestion_confirmation_revision"
        ),
    )

    id: Mapped[UUID] = mapped_column(primary_key=True, default=uuid4)
    draft_id: Mapped[UUID]
    field: Mapped[str] = mapped_column(String(40))
    observation_id: Mapped[UUID]
    evidence_id: Mapped[UUID]
    actor_id: Mapped[UUID] = mapped_column(ForeignKey("users.id"))
    reason: Mapped[str] = mapped_column(String(500))
    revision: Mapped[int]
    confirmed_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True), server_default=func.now()
    )


class ExtractionRun(Base):
    __tablename__ = "ingestion_extraction_runs"
    __table_args__ = (
        ForeignKeyConstraint(
            ["draft_id", "evidence_id"],
            ["ingestion_draft_evidence.draft_id", "ingestion_draft_evidence.evidence_id"],
        ),
        UniqueConstraint("draft_id", "request_id", name="uq_ingestion_extraction_request"),
        UniqueConstraint("id", "draft_id", "evidence_id", name="uq_ingestion_extraction_evidence"),
        CheckConstraint(
            "status IN ('SUCCEEDED', 'DISABLED', 'TIMEOUT', 'FAILED')",
            name="ck_ingestion_extraction_status",
        ),
    )

    id: Mapped[UUID] = mapped_column(primary_key=True, default=uuid4)
    draft_id: Mapped[UUID]
    evidence_id: Mapped[UUID]
    request_id: Mapped[UUID]
    actor_id: Mapped[UUID] = mapped_column(ForeignKey("users.id"))
    provider: Mapped[str | None] = mapped_column(String(64))
    status: Mapped[str] = mapped_column(String(16))
    completed_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True), server_default=func.now()
    )
