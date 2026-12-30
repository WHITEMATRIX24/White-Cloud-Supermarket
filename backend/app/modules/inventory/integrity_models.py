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
    text,
)
from sqlalchemy.dialects.postgresql import JSONB
from sqlalchemy.orm import Mapped, mapped_column

from app.db.base import Base
from app.modules.inventory.models import _BUCKET_EQUATION, StockBuckets

CUSTODY_CAUSES = (
    "RECEIVING",
    "AUTHENTICITY_HOLD",
    "EXPIRY",
    "SHORT_SHELF_LIFE",
    "MISSING_EXPIRY",
    "DAMAGE",
    "RECALL",
    "RETURNED",
    "OTHER",
    "UNCLASSIFIED",
    "RECOVERY",
)


class LotBinBalance(StockBuckets, Base):
    __tablename__ = "lot_bin_balances"
    __table_args__ = (
        ForeignKeyConstraint(["lot_id", "store_id"], ["lots.id", "lots.store_id"]),
        ForeignKeyConstraint(["bin_id", "store_id"], ["bins.id", "bins.store_id"]),
        UniqueConstraint("lot_id", "bin_id", "store_id", name="uq_lot_bins_scope"),
        CheckConstraint(_BUCKET_EQUATION, name="ck_lot_bins_buckets"),
        Index("ix_lot_bins_store_bin", "store_id", "bin_id"),
    )

    lot_id: Mapped[UUID] = mapped_column(primary_key=True)
    bin_id: Mapped[UUID] = mapped_column(primary_key=True)
    store_id: Mapped[UUID]


class BlockedCustody(Base):
    __tablename__ = "blocked_custody"
    __table_args__ = (
        ForeignKeyConstraint(
            ["lot_id", "bin_id"], ["lot_bin_balances.lot_id", "lot_bin_balances.bin_id"]
        ),
        CheckConstraint(f"cause IN {CUSTODY_CAUSES}", name="ck_blocked_custody_cause"),
        CheckConstraint("quantity > 0", name="ck_blocked_custody_quantity"),
    )

    lot_id: Mapped[UUID] = mapped_column(primary_key=True)
    bin_id: Mapped[UUID] = mapped_column(primary_key=True)
    cause: Mapped[str] = mapped_column(String(24), primary_key=True)
    quantity: Mapped[int] = mapped_column(BigInteger)


class MovementDetail(Base):
    __tablename__ = "stock_movement_details"

    movement_id: Mapped[UUID] = mapped_column(ForeignKey("stock_movements.id"), primary_key=True)
    request_id: Mapped[UUID]
    approval_actor_id: Mapped[UUID | None] = mapped_column(ForeignKey("users.id"))
    before: Mapped[dict] = mapped_column(JSONB)
    after: Mapped[dict] = mapped_column(JSONB)


class CountSession(Base):
    __tablename__ = "stock_count_sessions"
    __table_args__ = (
        UniqueConstraint("id", "store_id", name="uq_count_sessions_scope"),
        ForeignKeyConstraint(
            ["recount_of_id", "store_id"],
            ["stock_count_sessions.id", "stock_count_sessions.store_id"],
        ),
        CheckConstraint(
            "(submitted_at IS NULL AND review_status IS NULL) OR"
            " (submitted_at IS NOT NULL AND review_status IS NOT NULL"
            " AND review_status IN ('PENDING','STALE','REVIEWED','RECOUNT_REQUIRED'))",
            name="ck_count_session_state",
        ),
        Index("ix_count_sessions_store_id", "store_id", "id"),
    )

    id: Mapped[UUID] = mapped_column(primary_key=True, default=uuid4)
    store_id: Mapped[UUID] = mapped_column(ForeignKey("stores.id"))
    counter_id: Mapped[UUID] = mapped_column(ForeignKey("users.id"))
    recount_of_id: Mapped[UUID | None]
    review_status: Mapped[str | None] = mapped_column(String(20))
    reviewer_id: Mapped[UUID | None] = mapped_column(ForeignKey("users.id"))
    review_reason: Mapped[str | None] = mapped_column(String(500))
    created_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), server_default=func.now())
    submitted_at: Mapped[datetime | None] = mapped_column(DateTime(timezone=True))
    reviewed_at: Mapped[datetime | None] = mapped_column(DateTime(timezone=True))


class CountLine(Base):
    __tablename__ = "stock_count_lines"
    __table_args__ = (
        ForeignKeyConstraint(
            ["session_id", "store_id"], ["stock_count_sessions.id", "stock_count_sessions.store_id"]
        ),
        ForeignKeyConstraint(
            ["lot_id", "bin_id", "store_id"],
            ["lot_bin_balances.lot_id", "lot_bin_balances.bin_id", "lot_bin_balances.store_id"],
        ),
        ForeignKeyConstraint(
            ["evidence_id", "store_id"], ["evidence_objects.id", "evidence_objects.store_id"]
        ),
        UniqueConstraint("id", "store_id", "lot_id", "bin_id", name="uq_count_line_scope"),
        UniqueConstraint("session_id", "lot_id", "bin_id", name="uq_count_line_location"),
        CheckConstraint(
            "expected >= 0 AND (observed IS NULL OR observed >= 0) AND revision >= 1",
            name="ck_count_line_quantities",
        ),
        CheckConstraint(
            "(observed IS NULL AND discrepancy IS NULL AND observed_at IS NULL) OR"
            " (observed IS NOT NULL AND discrepancy IS NOT NULL AND observed_at IS NOT NULL"
            " AND discrepancy = observed - expected)",
            name="ck_count_line_discrepancy",
        ),
    )

    id: Mapped[UUID] = mapped_column(primary_key=True, default=uuid4)
    session_id: Mapped[UUID]
    store_id: Mapped[UUID]
    lot_id: Mapped[UUID]
    bin_id: Mapped[UUID]
    revision: Mapped[int] = mapped_column(BigInteger)
    expected: Mapped[int] = mapped_column(BigInteger)
    observed: Mapped[int | None] = mapped_column(BigInteger)
    discrepancy: Mapped[int | None] = mapped_column(BigInteger)
    evidence_id: Mapped[UUID | None]
    remarks: Mapped[str | None] = mapped_column(String(500))
    observed_at: Mapped[datetime | None] = mapped_column(DateTime(timezone=True))


class InventoryRequest(Base):
    __tablename__ = "inventory_requests"
    __table_args__ = (
        ForeignKeyConstraint(
            ["lot_id", "bin_id", "store_id"],
            ["lot_bin_balances.lot_id", "lot_bin_balances.bin_id", "lot_bin_balances.store_id"],
        ),
        ForeignKeyConstraint(
            ["count_line_id", "store_id", "lot_id", "bin_id"],
            [
                "stock_count_lines.id",
                "stock_count_lines.store_id",
                "stock_count_lines.lot_id",
                "stock_count_lines.bin_id",
            ],
        ),
        ForeignKeyConstraint(
            ["evidence_id", "store_id"], ["evidence_objects.id", "evidence_objects.store_id"]
        ),
        CheckConstraint("quantity > 0 AND revision >= 1", name="ck_inventory_request_quantity"),
        CheckConstraint(
            "(kind = 'ADJUSTMENT' AND count_line_id IS NOT NULL AND cause IS NULL)"
            " OR (kind = 'DISPOSAL' AND count_line_id IS NULL AND cause IS NOT NULL"
            " AND cause IN ('DAMAGE','EXPIRY','SHORT_SHELF_LIFE','RETURNED'))",
            name="ck_inventory_request_kind",
        ),
        CheckConstraint(
            "(state = 'PENDING' AND reviewer_id IS NULL AND decided_at IS NULL"
            " AND decision_reason IS NULL)"
            " OR (state IN ('APPROVED','REJECTED') AND reviewer_id IS NOT NULL"
            " AND reviewer_id <> maker_id AND decided_at IS NOT NULL"
            " AND decision_reason IS NOT NULL)",
            name="ck_inventory_request_review",
        ),
        Index(
            "uq_inventory_request_active_count",
            "count_line_id",
            unique=True,
            postgresql_where=text("state IN ('PENDING','APPROVED') AND count_line_id IS NOT NULL"),
        ),
        CheckConstraint(
            "damage_observation_id IS NULL OR (kind = 'DISPOSAL' AND cause = 'DAMAGE')",
            name="ck_inventory_request_damage_link",
        ),
        Index(
            "uq_inventory_request_active_damage",
            "damage_observation_id",
            unique=True,
            postgresql_where=text(
                "state IN ('PENDING','APPROVED') AND damage_observation_id IS NOT NULL"
            ),
        ),
        CheckConstraint(
            "recovery IS NULL OR (kind='DISPOSAL' AND cause='EXPIRY' "
            "AND jsonb_typeof(recovery)='array')",
            name="ck_inventory_recovery",
        ),
        Index("ix_inventory_requests_store_id", "store_id", "id"),
    )

    id: Mapped[UUID] = mapped_column(primary_key=True, default=uuid4)
    store_id: Mapped[UUID]
    lot_id: Mapped[UUID]
    bin_id: Mapped[UUID]
    damage_observation_id: Mapped[UUID | None] = mapped_column(
        ForeignKey("inventory_damage_observations.id")
    )
    count_line_id: Mapped[UUID | None]
    maker_id: Mapped[UUID] = mapped_column(ForeignKey("users.id"))
    reviewer_id: Mapped[UUID | None] = mapped_column(ForeignKey("users.id"))
    evidence_id: Mapped[UUID]
    kind: Mapped[str] = mapped_column(String(16))
    state: Mapped[str] = mapped_column(String(16), server_default="PENDING")
    cause: Mapped[str | None] = mapped_column(String(24))
    quantity: Mapped[int] = mapped_column(BigInteger)
    revision: Mapped[int] = mapped_column(BigInteger)
    reason: Mapped[str] = mapped_column(String(500))
    decision_reason: Mapped[str | None] = mapped_column(String(500))
    recovery: Mapped[list[dict] | None] = mapped_column(JSONB(none_as_null=True))
    created_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), server_default=func.now())
    decided_at: Mapped[datetime | None] = mapped_column(DateTime(timezone=True))


class DamageObservation(Base):
    __tablename__ = "inventory_damage_observations"
    __table_args__ = (
        ForeignKeyConstraint(
            ["lot_id", "bin_id", "store_id"],
            ["lot_bin_balances.lot_id", "lot_bin_balances.bin_id", "lot_bin_balances.store_id"],
        ),
        ForeignKeyConstraint(
            ["evidence_id", "store_id"], ["evidence_objects.id", "evidence_objects.store_id"]
        ),
        CheckConstraint("quantity > 0 AND revision >= 1", name="ck_damage_observation_quantity"),
        CheckConstraint("cause IN ('DAMAGE','RECALL','OTHER')", name="ck_damage_observation_cause"),
        Index("ix_damage_observations_store_id", "store_id", "id"),
    )

    id: Mapped[UUID] = mapped_column(primary_key=True, default=uuid4)
    store_id: Mapped[UUID]
    lot_id: Mapped[UUID]
    bin_id: Mapped[UUID]
    evidence_id: Mapped[UUID]
    actor_id: Mapped[UUID] = mapped_column(ForeignKey("users.id"))
    cause: Mapped[str] = mapped_column(String(24))
    quantity: Mapped[int] = mapped_column(BigInteger)
    revision: Mapped[int] = mapped_column(BigInteger)
    reason: Mapped[str] = mapped_column(String(500))
    deferred: Mapped[bool]
    request_id: Mapped[UUID]
    created_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), server_default=func.now())


class ReconciliationRun(Base):
    __tablename__ = "inventory_reconciliation_runs"
    __table_args__ = (
        Index("ix_reconciliation_runs_store_time", "store_id", "created_at"),
        UniqueConstraint(
            "store_id",
            "actor_id",
            "request_id",
            name="uq_reconciliation_run_request",
            postgresql_nulls_not_distinct=True,
        ),
        CheckConstraint(
            "issue_count >= 0 AND jsonb_array_length(findings) = issue_count",
            name="ck_reconciliation_issue_count",
        ),
    )

    id: Mapped[UUID] = mapped_column(primary_key=True, default=uuid4)
    store_id: Mapped[UUID] = mapped_column(ForeignKey("stores.id"))
    request_id: Mapped[UUID]
    actor_id: Mapped[UUID | None] = mapped_column(ForeignKey("users.id"))
    issue_count: Mapped[int]
    findings: Mapped[list[dict]] = mapped_column(JSONB)
    created_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), server_default=func.now())


class InventoryException(Base):
    __tablename__ = "inventory_exceptions"
    __table_args__ = (
        ForeignKeyConstraint(["lot_id", "store_id"], ["lots.id", "lots.store_id"]),
        UniqueConstraint("store_id", "issue_key", name="uq_inventory_exception_issue"),
        Index("ix_inventory_exceptions_store_id", "store_id", "id"),
    )

    id: Mapped[UUID] = mapped_column(primary_key=True, default=uuid4)
    store_id: Mapped[UUID] = mapped_column(ForeignKey("stores.id"))
    lot_id: Mapped[UUID | None]
    sku_id: Mapped[UUID | None] = mapped_column(ForeignKey("skus.id"))
    issue_key: Mapped[str] = mapped_column(String(150))
    code: Mapped[str] = mapped_column(String(50))
    details: Mapped[dict] = mapped_column(JSONB)
    request_id: Mapped[UUID]
    opened_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), server_default=func.now())
    last_seen_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True), server_default=func.now()
    )
    acknowledged_at: Mapped[datetime | None] = mapped_column(DateTime(timezone=True))
    acknowledged_by: Mapped[UUID | None] = mapped_column(ForeignKey("users.id"))
    acknowledgement: Mapped[str | None] = mapped_column(String(500))
    resolved_at: Mapped[datetime | None] = mapped_column(DateTime(timezone=True))
