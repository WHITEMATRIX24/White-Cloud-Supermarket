"""Add product ingestion, evidence provenance, and lot disposition safeguards."""

import sqlalchemy as sa
from sqlalchemy.dialects import postgresql

from alembic import op

revision = "0009_product_ingestion"
down_revision = "0008_catalogue_publication"
branch_labels = None
depends_on = None

PREVIOUS_CATEGORIES = ("LABEL", "PRODUCT_IMAGE", "PRODUCT", "LOT", "INVOICE")
EVIDENCE_CATEGORIES = (
    *PREVIOUS_CATEGORIES,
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
HISTORY_TABLES = (
    "ingestion_barcode_lookups",
    "ingestion_draft_evidence",
    "ingestion_observations",
    "ingestion_confirmations",
    "ingestion_extraction_runs",
)


def upgrade() -> None:
    op.create_table(
        "ingestion_provider_cache",
        sa.Column("key", sa.String(length=64), nullable=False),
        sa.Column("result", postgresql.JSONB(astext_type=sa.Text()), nullable=False),
        sa.Column("expires_at", sa.DateTime(timezone=True), nullable=False),
        sa.PrimaryKeyConstraint("key"),
    )
    op.create_index(
        op.f("ix_ingestion_provider_cache_expires_at"),
        "ingestion_provider_cache",
        ["expires_at"],
        unique=False,
    )
    op.create_table(
        "ingestion_barcode_lookups",
        sa.Column("id", sa.Uuid(), nullable=False),
        sa.Column("store_id", sa.Uuid(), nullable=False),
        sa.Column("actor_id", sa.Uuid(), nullable=False),
        sa.Column("scheme", sa.String(length=16), nullable=False),
        sa.Column("normalized_barcode", sa.String(length=64), nullable=False),
        sa.Column("results", postgresql.JSONB(astext_type=sa.Text()), nullable=False),
        sa.Column("request_id", sa.Uuid(), nullable=False),
        sa.Column(
            "created_at",
            sa.DateTime(timezone=True),
            server_default=sa.text("now()"),
            nullable=False,
        ),
        sa.ForeignKeyConstraint(
            ["actor_id"],
            ["users.id"],
        ),
        sa.ForeignKeyConstraint(
            ["store_id"],
            ["stores.id"],
        ),
        sa.PrimaryKeyConstraint("id"),
        sa.UniqueConstraint("id", "store_id", name="uq_barcode_lookup_store"),
    )
    op.create_index(
        op.f("ix_ingestion_barcode_lookups_store_id"),
        "ingestion_barcode_lookups",
        ["store_id"],
        unique=False,
    )
    op.create_table(
        "ingestion_supplier_catalogue",
        sa.Column("id", sa.Uuid(), nullable=False),
        sa.Column("store_id", sa.Uuid(), nullable=False),
        sa.Column("supplier_id", sa.Uuid(), nullable=False),
        sa.Column("scheme", sa.String(length=16), nullable=False),
        sa.Column("normalized_barcode", sa.String(length=64), nullable=False),
        sa.Column("purchase_ref", sa.String(length=120), nullable=False),
        sa.Column("fields", postgresql.JSONB(astext_type=sa.Text()), nullable=False),
        sa.Column("authorized", sa.Boolean(), server_default="false", nullable=False),
        sa.Column(
            "updated_at",
            sa.DateTime(timezone=True),
            server_default=sa.text("now()"),
            nullable=False,
        ),
        sa.ForeignKeyConstraint(
            ["store_id"],
            ["stores.id"],
        ),
        sa.ForeignKeyConstraint(
            ["supplier_id"],
            ["suppliers.id"],
        ),
        sa.PrimaryKeyConstraint("id"),
        sa.UniqueConstraint(
            "store_id",
            "supplier_id",
            "scheme",
            "normalized_barcode",
            "purchase_ref",
            name="uq_ingestion_supplier_reference",
        ),
    )
    op.create_index(
        "ix_ingestion_supplier_lookup",
        "ingestion_supplier_catalogue",
        ["store_id", "scheme", "normalized_barcode"],
        unique=False,
    )
    op.create_table(
        "ingestion_drafts",
        sa.Column("id", sa.Uuid(), nullable=False),
        sa.Column("store_id", sa.Uuid(), nullable=False),
        sa.Column("created_by", sa.Uuid(), nullable=False),
        sa.Column("client_draft_id", sa.Uuid(), nullable=False),
        sa.Column("creation_fingerprint", sa.String(length=64), nullable=False),
        sa.Column("scheme", sa.String(length=16), nullable=False),
        sa.Column("normalized_barcode", sa.String(length=64), nullable=False),
        sa.Column("lookup_id", sa.Uuid(), nullable=True),
        sa.Column("candidate_sku_id", sa.Uuid(), nullable=True),
        sa.Column("candidate_version_id", sa.Uuid(), nullable=True),
        sa.Column("supplier_id", sa.Uuid(), nullable=True),
        sa.Column("purchase_ref", sa.String(length=120), nullable=True),
        sa.Column("state", sa.String(length=16), server_default="CAPTURE", nullable=False),
        sa.Column("revision", sa.Integer(), server_default="1", nullable=False),
        sa.Column("trust_tier", sa.Integer(), server_default="4", nullable=False),
        sa.Column("trust_reasons", postgresql.JSONB(astext_type=sa.Text()), nullable=False),
        sa.Column("submitted_sku_id", sa.Uuid(), nullable=True),
        sa.Column("submitted_version_id", sa.Uuid(), nullable=True),
        sa.Column("submitted_at", sa.DateTime(timezone=True), nullable=True),
        sa.Column(
            "created_at",
            sa.DateTime(timezone=True),
            server_default=sa.text("now()"),
            nullable=False,
        ),
        sa.Column(
            "updated_at",
            sa.DateTime(timezone=True),
            server_default=sa.text("now()"),
            nullable=False,
        ),
        sa.CheckConstraint(
            "(state = 'SUBMITTED' AND submitted_version_id IS NOT NULL"
            " AND submitted_sku_id IS NOT NULL AND submitted_at IS NOT NULL)"
            " OR (state <> 'SUBMITTED' AND submitted_version_id IS NULL"
            " AND submitted_sku_id IS NULL AND submitted_at IS NULL)",
            name="ck_ingestion_submission",
        ),
        sa.CheckConstraint(
            "state IN ('CAPTURE', 'REVIEW', 'CORRECTION', 'SUBMITTED', 'ABANDONED')",
            name="ck_ingestion_draft_state",
        ),
        sa.CheckConstraint(
            "candidate_version_id IS NULL OR candidate_sku_id IS NOT NULL",
            name="ck_ingestion_candidate_scope",
        ),
        sa.CheckConstraint(
            "revision > 0 AND trust_tier BETWEEN 1 AND 4", name="ck_ingestion_draft_counters"
        ),
        sa.ForeignKeyConstraint(
            ["candidate_sku_id"],
            ["skus.id"],
        ),
        sa.ForeignKeyConstraint(
            ["candidate_version_id", "candidate_sku_id"],
            ["product_versions.id", "product_versions.sku_id"],
        ),
        sa.ForeignKeyConstraint(
            ["created_by"],
            ["users.id"],
        ),
        sa.ForeignKeyConstraint(
            ["lookup_id", "store_id"],
            ["ingestion_barcode_lookups.id", "ingestion_barcode_lookups.store_id"],
        ),
        sa.ForeignKeyConstraint(
            ["store_id"],
            ["stores.id"],
        ),
        sa.ForeignKeyConstraint(
            ["submitted_version_id", "submitted_sku_id"],
            ["product_versions.id", "product_versions.sku_id"],
        ),
        sa.ForeignKeyConstraint(
            ["supplier_id"],
            ["suppliers.id"],
        ),
        sa.PrimaryKeyConstraint("id"),
        sa.UniqueConstraint("id", "store_id", name="uq_ingestion_draft_store"),
        sa.UniqueConstraint("store_id", "client_draft_id", name="uq_ingestion_client_draft"),
    )
    op.create_index(
        "ix_ingestion_draft_review", "ingestion_drafts", ["store_id", "state", "id"], unique=False
    )
    op.create_table(
        "ingestion_draft_evidence",
        sa.Column("draft_id", sa.Uuid(), nullable=False),
        sa.Column("evidence_id", sa.Uuid(), nullable=False),
        sa.Column("store_id", sa.Uuid(), nullable=False),
        sa.Column("actor_id", sa.Uuid(), nullable=False),
        sa.Column(
            "attached_at",
            sa.DateTime(timezone=True),
            server_default=sa.text("now()"),
            nullable=False,
        ),
        sa.ForeignKeyConstraint(
            ["actor_id"],
            ["users.id"],
        ),
        sa.ForeignKeyConstraint(
            ["draft_id", "store_id"],
            ["ingestion_drafts.id", "ingestion_drafts.store_id"],
        ),
        sa.ForeignKeyConstraint(
            ["evidence_id", "store_id"],
            ["evidence_objects.id", "evidence_objects.store_id"],
        ),
        sa.PrimaryKeyConstraint("draft_id", "evidence_id"),
    )
    op.create_table(
        "ingestion_extraction_runs",
        sa.Column("id", sa.Uuid(), nullable=False),
        sa.Column("draft_id", sa.Uuid(), nullable=False),
        sa.Column("evidence_id", sa.Uuid(), nullable=False),
        sa.Column("request_id", sa.Uuid(), nullable=False),
        sa.Column("actor_id", sa.Uuid(), nullable=False),
        sa.Column("provider", sa.String(length=64), nullable=True),
        sa.Column("status", sa.String(length=16), nullable=False),
        sa.Column(
            "completed_at",
            sa.DateTime(timezone=True),
            server_default=sa.text("now()"),
            nullable=False,
        ),
        sa.CheckConstraint(
            "status IN ('SUCCEEDED', 'DISABLED', 'TIMEOUT', 'FAILED')",
            name="ck_ingestion_extraction_status",
        ),
        sa.ForeignKeyConstraint(
            ["actor_id"],
            ["users.id"],
        ),
        sa.ForeignKeyConstraint(
            ["draft_id", "evidence_id"],
            ["ingestion_draft_evidence.draft_id", "ingestion_draft_evidence.evidence_id"],
        ),
        sa.PrimaryKeyConstraint("id"),
        sa.UniqueConstraint("draft_id", "request_id", name="uq_ingestion_extraction_request"),
        sa.UniqueConstraint(
            "id", "draft_id", "evidence_id", name="uq_ingestion_extraction_evidence"
        ),
    )
    op.create_table(
        "ingestion_observations",
        sa.Column("id", sa.Uuid(), nullable=False),
        sa.Column("draft_id", sa.Uuid(), nullable=False),
        sa.Column("store_id", sa.Uuid(), nullable=False),
        sa.Column("field", sa.String(length=40), nullable=False),
        sa.Column("value", postgresql.JSONB(astext_type=sa.Text()), nullable=False),
        sa.Column("source", sa.String(length=16), nullable=False),
        sa.Column("provider", sa.String(length=64), nullable=True),
        sa.Column("provider_reference", sa.String(length=200), nullable=True),
        sa.Column("extraction_id", sa.Uuid(), nullable=True),
        sa.Column("evidence_id", sa.Uuid(), nullable=True),
        sa.Column("actor_id", sa.Uuid(), nullable=True),
        sa.Column("confidence", sa.Integer(), nullable=True),
        sa.Column("revision", sa.Integer(), nullable=False),
        sa.Column(
            "observed_at",
            sa.DateTime(timezone=True),
            server_default=sa.text("now()"),
            nullable=False,
        ),
        sa.CheckConstraint(
            "source IN ('APPROVED', 'PENDING', 'SUPPLIER', 'PROVIDER', 'OCR', 'STAFF')",
            name="ck_ingestion_observation_source",
        ),
        sa.CheckConstraint(
            "confidence BETWEEN 0 AND 100", name="ck_ingestion_observation_confidence"
        ),
        sa.CheckConstraint(
            "(source = 'OCR') = (extraction_id IS NOT NULL AND evidence_id IS NOT NULL)",
            name="ck_ingestion_observation_extraction",
        ),
        sa.ForeignKeyConstraint(
            ["extraction_id", "draft_id", "evidence_id"],
            [
                "ingestion_extraction_runs.id",
                "ingestion_extraction_runs.draft_id",
                "ingestion_extraction_runs.evidence_id",
            ],
        ),
        sa.ForeignKeyConstraint(
            ["actor_id"],
            ["users.id"],
        ),
        sa.ForeignKeyConstraint(
            ["draft_id", "evidence_id"],
            ["ingestion_draft_evidence.draft_id", "ingestion_draft_evidence.evidence_id"],
        ),
        sa.ForeignKeyConstraint(
            ["draft_id", "store_id"],
            ["ingestion_drafts.id", "ingestion_drafts.store_id"],
        ),
        sa.PrimaryKeyConstraint("id"),
        sa.UniqueConstraint("id", "draft_id", "field", name="uq_ingestion_observation_field"),
    )
    op.create_index(
        "ix_ingestion_observation_draft_field",
        "ingestion_observations",
        ["draft_id", "field"],
        unique=False,
    )
    op.create_table(
        "ingestion_confirmations",
        sa.Column("id", sa.Uuid(), nullable=False),
        sa.Column("draft_id", sa.Uuid(), nullable=False),
        sa.Column("field", sa.String(length=40), nullable=False),
        sa.Column("observation_id", sa.Uuid(), nullable=False),
        sa.Column("evidence_id", sa.Uuid(), nullable=False),
        sa.Column("actor_id", sa.Uuid(), nullable=False),
        sa.Column("reason", sa.String(length=500), nullable=False),
        sa.Column("revision", sa.Integer(), nullable=False),
        sa.Column(
            "confirmed_at",
            sa.DateTime(timezone=True),
            server_default=sa.text("now()"),
            nullable=False,
        ),
        sa.ForeignKeyConstraint(
            ["actor_id"],
            ["users.id"],
        ),
        sa.ForeignKeyConstraint(
            ["draft_id", "evidence_id"],
            ["ingestion_draft_evidence.draft_id", "ingestion_draft_evidence.evidence_id"],
        ),
        sa.ForeignKeyConstraint(
            ["observation_id", "draft_id", "field"],
            [
                "ingestion_observations.id",
                "ingestion_observations.draft_id",
                "ingestion_observations.field",
            ],
        ),
        sa.PrimaryKeyConstraint("id"),
        sa.UniqueConstraint(
            "draft_id", "field", "revision", name="uq_ingestion_confirmation_revision"
        ),
    )
    op.add_column(
        "lots",
        sa.Column(
            "blocked_cause", sa.String(length=24), server_default="UNCLASSIFIED", nullable=False
        ),
    )
    op.alter_column(
        "product_version_origins", "predecessor_id", existing_type=sa.UUID(), nullable=True
    )
    op.drop_constraint("ck_evidence_category", "evidence_objects", type_="check")
    op.create_check_constraint(
        "ck_evidence_category", "evidence_objects", f"category IN {EVIDENCE_CATEGORIES}"
    )
    op.create_check_constraint(
        "ck_lots_blocked_cause",
        "lots",
        "blocked_cause IN ('NONE', 'RECEIVING', 'AUTHENTICITY_HOLD', 'DAMAGE',"
        " 'EXPIRY', 'OTHER', 'UNCLASSIFIED')",
    )
    op.create_check_constraint(
        "ck_lots_blocked_cause_present", "lots", "blocked_on_hand = 0 OR blocked_cause <> 'NONE'"
    )
    op.execute(
        "UPDATE lots SET blocked_cause = 'NONE' WHERE status = 'LIVE' AND blocked_on_hand = 0"
    )
    op.execute("""
        UPDATE lots AS l SET blocked_cause = 'RECEIVING'
        WHERE l.status = 'PENDING' AND l.physical_on_hand = l.blocked_on_hand
        AND l.blocked_on_hand > 0 AND l.reserved = 0
        AND (SELECT count(*) FROM stock_movements WHERE lot_id = l.id) = 1
        AND EXISTS (
            SELECT 1 FROM stock_movements AS m
            WHERE m.lot_id = l.id AND m.kind = 'RECEIPT'
            AND m.operation_id = l.stock_receipt_id AND m.sequence = l.line_number
            AND m.physical_delta = l.physical_on_hand AND m.blocked_delta = l.blocked_on_hand
        )
    """)
    op.execute("""
        CREATE FUNCTION reject_ingestion_history_changes() RETURNS trigger
        LANGUAGE plpgsql AS $$
        BEGIN
            RAISE EXCEPTION 'Ingestion history is append-only' USING ERRCODE = '55000';
        END;
        $$
    """)
    for table in HISTORY_TABLES:
        op.execute(f"""
            CREATE TRIGGER ingestion_history_immutable
            BEFORE UPDATE OR DELETE OR TRUNCATE ON {table}
            FOR EACH STATEMENT EXECUTE FUNCTION reject_ingestion_history_changes()
        """)


def downgrade() -> None:
    op.drop_constraint("ck_evidence_category", "evidence_objects", type_="check")
    op.create_check_constraint(
        "ck_evidence_category", "evidence_objects", f"category IN {PREVIOUS_CATEGORIES}"
    )
    op.drop_constraint("ck_lots_blocked_cause_present", "lots", type_="check")
    op.drop_constraint("ck_lots_blocked_cause", "lots", type_="check")
    op.alter_column(
        "product_version_origins", "predecessor_id", existing_type=sa.UUID(), nullable=False
    )
    op.drop_column("lots", "blocked_cause")
    op.drop_table("ingestion_confirmations")
    op.drop_index("ix_ingestion_observation_draft_field", table_name="ingestion_observations")
    op.drop_table("ingestion_observations")
    op.drop_table("ingestion_extraction_runs")
    op.drop_table("ingestion_draft_evidence")
    op.drop_index("ix_ingestion_draft_review", table_name="ingestion_drafts")
    op.drop_table("ingestion_drafts")
    op.drop_index("ix_ingestion_supplier_lookup", table_name="ingestion_supplier_catalogue")
    op.drop_table("ingestion_supplier_catalogue")
    op.drop_index(
        op.f("ix_ingestion_barcode_lookups_store_id"), table_name="ingestion_barcode_lookups"
    )
    op.drop_table("ingestion_barcode_lookups")
    op.drop_index(
        op.f("ix_ingestion_provider_cache_expires_at"), table_name="ingestion_provider_cache"
    )
    op.drop_table("ingestion_provider_cache")
    op.execute("DROP FUNCTION reject_ingestion_history_changes()")
