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
from sqlalchemy.dialects.postgresql import JSONB
from sqlalchemy.orm import Mapped, mapped_column

from app.db.base import Base


class VerificationFields:
    id: Mapped[UUID] = mapped_column(primary_key=True, default=uuid4)
    product_version_id: Mapped[UUID] = mapped_column(ForeignKey("product_versions.id"))
    store_id: Mapped[UUID] = mapped_column(ForeignKey("stores.id"))
    outcome: Mapped[str] = mapped_column(String(16))
    reason: Mapped[str] = mapped_column(String(500))
    risk_reasons: Mapped[list[str]] = mapped_column(JSONB)
    evidence_bundle_id: Mapped[UUID]
    previous_id: Mapped[UUID | None]
    actor_user_id: Mapped[UUID] = mapped_column(ForeignKey("users.id"))
    request_id: Mapped[UUID]
    decided_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), server_default=func.now())


class ProductAuthenticityDecision(VerificationFields, Base):
    __tablename__ = "product_authenticity_decisions"
    __table_args__ = (
        CheckConstraint(
            "outcome IN ('VERIFIED', 'HELD', 'REJECTED')", name="ck_product_auth_outcome"
        ),
        CheckConstraint("id <> previous_id", name="ck_product_auth_no_self_reference"),
        CheckConstraint(
            "jsonb_typeof(risk_reasons) = 'array'"
            " AND (outcome <> 'VERIFIED' OR risk_reasons = '[]'::jsonb)",
            name="ck_product_auth_risk",
        ),
        UniqueConstraint("id", "product_version_id", "store_id", name="uq_product_auth_scope"),
        UniqueConstraint("previous_id", name="uq_product_auth_successor"),
        ForeignKeyConstraint(
            ["previous_id", "product_version_id", "store_id"],
            [
                "product_authenticity_decisions.id",
                "product_authenticity_decisions.product_version_id",
                "product_authenticity_decisions.store_id",
            ],
        ),
        ForeignKeyConstraint(
            ["evidence_bundle_id", "store_id"], ["evidence_bundles.id", "evidence_bundles.store_id"]
        ),
        Index(
            "uq_product_auth_first",
            "product_version_id",
            "store_id",
            unique=True,
            postgresql_where=text("previous_id IS NULL"),
        ),
    )


class LotAuthenticityDecision(VerificationFields, Base):
    __tablename__ = "lot_authenticity_decisions"
    __table_args__ = (
        CheckConstraint(
            "outcome IN ('VERIFIED', 'HELD', 'REJECTED', 'RELEASED')", name="ck_lot_auth_outcome"
        ),
        CheckConstraint("id <> previous_id", name="ck_lot_auth_no_self_reference"),
        CheckConstraint(
            "jsonb_typeof(risk_reasons) = 'array'"
            " AND (outcome NOT IN ('VERIFIED', 'RELEASED') OR risk_reasons = '[]'::jsonb)",
            name="ck_lot_auth_risk",
        ),
        UniqueConstraint("id", "lot_id", name="uq_lot_auth_scope"),
        UniqueConstraint("previous_id", name="uq_lot_auth_successor"),
        ForeignKeyConstraint(
            ["previous_id", "lot_id"],
            ["lot_authenticity_decisions.id", "lot_authenticity_decisions.lot_id"],
        ),
        ForeignKeyConstraint(
            ["lot_id", "store_id", "product_version_id"],
            ["lots.id", "lots.store_id", "lots.product_version_id"],
        ),
        ForeignKeyConstraint(
            ["evidence_bundle_id", "store_id"], ["evidence_bundles.id", "evidence_bundles.store_id"]
        ),
        Index(
            "uq_lot_auth_first", "lot_id", unique=True, postgresql_where=text("previous_id IS NULL")
        ),
    )

    lot_id: Mapped[UUID]
