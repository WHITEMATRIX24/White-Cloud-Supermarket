"""Add inventory custody, count, adjustment and reconciliation records."""

from collections.abc import Sequence

import sqlalchemy as sa
from sqlalchemy.dialects import postgresql

from alembic import op

revision: str = "0010_inventory_integrity"
down_revision: str | None = "0009_product_ingestion"
branch_labels: str | Sequence[str] | None = None
depends_on: str | Sequence[str] | None = None


def upgrade() -> None:
    op.add_column(
        "lots",
        sa.Column("safety_hold", sa.Boolean(), server_default=sa.text("false"), nullable=False),
    )
    op.create_unique_constraint("uq_lots_id_store", "lots", ["id", "store_id"])
    op.create_index("ix_lots_store_expiry", "lots", ["store_id", "expires_on", "id"])
    op.create_index("ix_lots_store_sku", "lots", ["store_id", "sku_id", "id"])
    op.drop_constraint("ck_lots_blocked_cause", "lots", type_="check")
    op.create_check_constraint(
        "ck_lots_blocked_cause",
        "lots",
        "blocked_cause IN ('NONE', 'RECEIVING', 'AUTHENTICITY_HOLD', 'DAMAGE',"
        " 'EXPIRY', 'OTHER', 'UNCLASSIFIED', 'SHORT_SHELF_LIFE',"
        " 'MISSING_EXPIRY', 'RECALL', 'RETURNED', 'MIXED')",
    )
    op.create_table(
        "inventory_reconciliation_runs",
        sa.Column("id", sa.Uuid(), nullable=False),
        sa.Column("store_id", sa.Uuid(), nullable=False),
        sa.Column("request_id", sa.Uuid(), nullable=False),
        sa.Column("actor_id", sa.Uuid(), nullable=True),
        sa.Column("issue_count", sa.Integer(), nullable=False),
        sa.Column("findings", postgresql.JSONB(), nullable=False),
        sa.Column(
            "created_at",
            sa.DateTime(timezone=True),
            server_default=sa.text("now()"),
            nullable=False,
        ),
        sa.CheckConstraint(
            "issue_count >= 0 AND jsonb_array_length(findings) = issue_count",
            name="ck_reconciliation_issue_count",
        ),
        sa.ForeignKeyConstraint(
            ["actor_id"],
            ["users.id"],
        ),
        sa.ForeignKeyConstraint(
            ["store_id"],
            ["stores.id"],
        ),
        sa.UniqueConstraint(
            "store_id",
            "actor_id",
            "request_id",
            name="uq_reconciliation_run_request",
            postgresql_nulls_not_distinct=True,
        ),
        sa.PrimaryKeyConstraint("id"),
    )
    op.create_index(
        "ix_reconciliation_runs_store_time",
        "inventory_reconciliation_runs",
        ["store_id", "created_at"],
        unique=False,
    )
    op.create_table(
        "stock_count_sessions",
        sa.Column("id", sa.Uuid(), nullable=False),
        sa.Column("store_id", sa.Uuid(), nullable=False),
        sa.Column("counter_id", sa.Uuid(), nullable=False),
        sa.Column("recount_of_id", sa.Uuid(), nullable=True),
        sa.Column("review_status", sa.String(length=20), nullable=True),
        sa.Column("reviewer_id", sa.Uuid(), nullable=True),
        sa.Column("review_reason", sa.String(length=500), nullable=True),
        sa.Column(
            "created_at",
            sa.DateTime(timezone=True),
            server_default=sa.text("now()"),
            nullable=False,
        ),
        sa.Column("submitted_at", sa.DateTime(timezone=True), nullable=True),
        sa.Column("reviewed_at", sa.DateTime(timezone=True), nullable=True),
        sa.CheckConstraint(
            "(submitted_at IS NULL AND review_status IS NULL) OR"
            " (submitted_at IS NOT NULL AND review_status IS NOT NULL"
            " AND review_status IN ('PENDING','STALE','REVIEWED','RECOUNT_REQUIRED'))",
            name="ck_count_session_state",
        ),
        sa.ForeignKeyConstraint(
            ["counter_id"],
            ["users.id"],
        ),
        sa.ForeignKeyConstraint(
            ["recount_of_id", "store_id"],
            ["stock_count_sessions.id", "stock_count_sessions.store_id"],
        ),
        sa.ForeignKeyConstraint(
            ["reviewer_id"],
            ["users.id"],
        ),
        sa.ForeignKeyConstraint(
            ["store_id"],
            ["stores.id"],
        ),
        sa.PrimaryKeyConstraint("id"),
        sa.UniqueConstraint("id", "store_id", name="uq_count_sessions_scope"),
    )
    op.create_index(
        "ix_count_sessions_store_id", "stock_count_sessions", ["store_id", "id"], unique=False
    )
    op.create_table(
        "inventory_exceptions",
        sa.Column("id", sa.Uuid(), nullable=False),
        sa.Column("store_id", sa.Uuid(), nullable=False),
        sa.Column("lot_id", sa.Uuid(), nullable=True),
        sa.Column("sku_id", sa.Uuid(), nullable=True),
        sa.Column("issue_key", sa.String(length=150), nullable=False),
        sa.Column("code", sa.String(length=50), nullable=False),
        sa.Column("details", postgresql.JSONB(astext_type=sa.Text()), nullable=False),
        sa.Column("request_id", sa.Uuid(), nullable=False),
        sa.Column(
            "opened_at", sa.DateTime(timezone=True), server_default=sa.text("now()"), nullable=False
        ),
        sa.Column(
            "last_seen_at",
            sa.DateTime(timezone=True),
            server_default=sa.text("now()"),
            nullable=False,
        ),
        sa.Column("acknowledged_at", sa.DateTime(timezone=True), nullable=True),
        sa.Column("acknowledged_by", sa.Uuid(), nullable=True),
        sa.Column("acknowledgement", sa.String(length=500), nullable=True),
        sa.Column("resolved_at", sa.DateTime(timezone=True), nullable=True),
        sa.ForeignKeyConstraint(
            ["acknowledged_by"],
            ["users.id"],
        ),
        sa.ForeignKeyConstraint(
            ["lot_id", "store_id"],
            ["lots.id", "lots.store_id"],
        ),
        sa.ForeignKeyConstraint(
            ["sku_id"],
            ["skus.id"],
        ),
        sa.ForeignKeyConstraint(
            ["store_id"],
            ["stores.id"],
        ),
        sa.PrimaryKeyConstraint("id"),
        sa.UniqueConstraint("store_id", "issue_key", name="uq_inventory_exception_issue"),
    )
    op.create_index(
        "ix_inventory_exceptions_store_id", "inventory_exceptions", ["store_id", "id"], unique=False
    )
    op.create_table(
        "lot_bin_balances",
        sa.Column("lot_id", sa.Uuid(), nullable=False),
        sa.Column("bin_id", sa.Uuid(), nullable=False),
        sa.Column("store_id", sa.Uuid(), nullable=False),
        sa.Column("physical_on_hand", sa.BigInteger(), server_default="0", nullable=False),
        sa.Column("sellable_on_hand", sa.BigInteger(), server_default="0", nullable=False),
        sa.Column("reserved", sa.BigInteger(), server_default="0", nullable=False),
        sa.Column("picked_for_orders", sa.BigInteger(), server_default="0", nullable=False),
        sa.Column("blocked_on_hand", sa.BigInteger(), server_default="0", nullable=False),
        sa.CheckConstraint(
            "physical_on_hand = sellable_on_hand + picked_for_orders + blocked_on_hand"
            " AND blocked_on_hand >= 0 AND picked_for_orders >= 0"
            " AND reserved >= 0 AND reserved <= sellable_on_hand",
            name="ck_lot_bins_buckets",
        ),
        sa.ForeignKeyConstraint(
            ["bin_id", "store_id"],
            ["bins.id", "bins.store_id"],
        ),
        sa.ForeignKeyConstraint(
            ["lot_id", "store_id"],
            ["lots.id", "lots.store_id"],
        ),
        sa.PrimaryKeyConstraint("lot_id", "bin_id"),
        sa.UniqueConstraint("lot_id", "bin_id", "store_id", name="uq_lot_bins_scope"),
    )
    op.create_index(
        "ix_lot_bins_store_bin", "lot_bin_balances", ["store_id", "bin_id"], unique=False
    )
    op.create_table(
        "blocked_custody",
        sa.Column("lot_id", sa.Uuid(), nullable=False),
        sa.Column("bin_id", sa.Uuid(), nullable=False),
        sa.Column("cause", sa.String(length=24), nullable=False),
        sa.Column("quantity", sa.BigInteger(), nullable=False),
        sa.CheckConstraint(
            "cause IN ('RECEIVING', 'AUTHENTICITY_HOLD', 'EXPIRY', 'SHORT_SHELF_LIFE',"
            " 'MISSING_EXPIRY', 'DAMAGE', 'RECALL', 'RETURNED', 'OTHER', 'UNCLASSIFIED')",
            name="ck_blocked_custody_cause",
        ),
        sa.CheckConstraint("quantity > 0", name="ck_blocked_custody_quantity"),
        sa.ForeignKeyConstraint(
            ["lot_id", "bin_id"],
            ["lot_bin_balances.lot_id", "lot_bin_balances.bin_id"],
        ),
        sa.PrimaryKeyConstraint("lot_id", "bin_id", "cause"),
    )
    op.create_table(
        "stock_count_lines",
        sa.Column("id", sa.Uuid(), nullable=False),
        sa.Column("session_id", sa.Uuid(), nullable=False),
        sa.Column("store_id", sa.Uuid(), nullable=False),
        sa.Column("lot_id", sa.Uuid(), nullable=False),
        sa.Column("bin_id", sa.Uuid(), nullable=False),
        sa.Column("revision", sa.BigInteger(), nullable=False),
        sa.Column("expected", sa.BigInteger(), nullable=False),
        sa.Column("observed", sa.BigInteger(), nullable=True),
        sa.Column("discrepancy", sa.BigInteger(), nullable=True),
        sa.Column("evidence_id", sa.Uuid(), nullable=True),
        sa.Column("remarks", sa.String(length=500), nullable=True),
        sa.Column("observed_at", sa.DateTime(timezone=True), nullable=True),
        sa.CheckConstraint(
            "(observed IS NULL AND discrepancy IS NULL) OR discrepancy = observed - expected",
            name="ck_count_line_discrepancy",
        ),
        sa.CheckConstraint(
            "expected >= 0 AND (observed IS NULL OR observed >= 0) AND revision >= 1",
            name="ck_count_line_quantities",
        ),
        sa.ForeignKeyConstraint(
            ["evidence_id", "store_id"],
            ["evidence_objects.id", "evidence_objects.store_id"],
        ),
        sa.ForeignKeyConstraint(
            ["lot_id", "bin_id", "store_id"],
            ["lot_bin_balances.lot_id", "lot_bin_balances.bin_id", "lot_bin_balances.store_id"],
        ),
        sa.ForeignKeyConstraint(
            ["session_id", "store_id"],
            ["stock_count_sessions.id", "stock_count_sessions.store_id"],
        ),
        sa.PrimaryKeyConstraint("id"),
        sa.UniqueConstraint("id", "store_id", "lot_id", "bin_id", name="uq_count_line_scope"),
        sa.UniqueConstraint("session_id", "lot_id", "bin_id", name="uq_count_line_location"),
    )
    op.create_table(
        "stock_movement_details",
        sa.Column("movement_id", sa.Uuid(), nullable=False),
        sa.Column("request_id", sa.Uuid(), nullable=False),
        sa.Column("approval_actor_id", sa.Uuid(), nullable=True),
        sa.Column("before", postgresql.JSONB(astext_type=sa.Text()), nullable=False),
        sa.Column("after", postgresql.JSONB(astext_type=sa.Text()), nullable=False),
        sa.ForeignKeyConstraint(
            ["approval_actor_id"],
            ["users.id"],
        ),
        sa.ForeignKeyConstraint(
            ["movement_id"],
            ["stock_movements.id"],
        ),
        sa.PrimaryKeyConstraint("movement_id"),
    )
    op.create_table(
        "inventory_requests",
        sa.Column("id", sa.Uuid(), nullable=False),
        sa.Column("store_id", sa.Uuid(), nullable=False),
        sa.Column("lot_id", sa.Uuid(), nullable=False),
        sa.Column("bin_id", sa.Uuid(), nullable=False),
        sa.Column("count_line_id", sa.Uuid(), nullable=True),
        sa.Column("maker_id", sa.Uuid(), nullable=False),
        sa.Column("reviewer_id", sa.Uuid(), nullable=True),
        sa.Column("evidence_id", sa.Uuid(), nullable=False),
        sa.Column("kind", sa.String(length=16), nullable=False),
        sa.Column("state", sa.String(length=16), server_default="PENDING", nullable=False),
        sa.Column("cause", sa.String(length=24), nullable=True),
        sa.Column("quantity", sa.BigInteger(), nullable=False),
        sa.Column("revision", sa.BigInteger(), nullable=False),
        sa.Column("reason", sa.String(length=500), nullable=False),
        sa.Column("decision_reason", sa.String(length=500), nullable=True),
        sa.Column(
            "created_at",
            sa.DateTime(timezone=True),
            server_default=sa.text("now()"),
            nullable=False,
        ),
        sa.Column("decided_at", sa.DateTime(timezone=True), nullable=True),
        sa.CheckConstraint(
            "(kind = 'ADJUSTMENT' AND count_line_id IS NOT NULL AND cause IS NULL)"
            " OR (kind = 'DISPOSAL' AND count_line_id IS NULL AND cause IS NOT NULL"
            " AND cause IN ('DAMAGE','EXPIRY','SHORT_SHELF_LIFE'))",
            name="ck_inventory_request_kind",
        ),
        sa.CheckConstraint(
            "(state = 'PENDING' AND reviewer_id IS NULL AND decided_at IS NULL"
            " AND decision_reason IS NULL)"
            " OR (state IN ('APPROVED','REJECTED') AND reviewer_id IS NOT NULL"
            " AND reviewer_id <> maker_id AND decided_at IS NOT NULL"
            " AND decision_reason IS NOT NULL)",
            name="ck_inventory_request_review",
        ),
        sa.CheckConstraint("quantity > 0 AND revision >= 1", name="ck_inventory_request_quantity"),
        sa.ForeignKeyConstraint(
            ["count_line_id", "store_id", "lot_id", "bin_id"],
            [
                "stock_count_lines.id",
                "stock_count_lines.store_id",
                "stock_count_lines.lot_id",
                "stock_count_lines.bin_id",
            ],
        ),
        sa.ForeignKeyConstraint(
            ["evidence_id", "store_id"],
            ["evidence_objects.id", "evidence_objects.store_id"],
        ),
        sa.ForeignKeyConstraint(
            ["lot_id", "bin_id", "store_id"],
            ["lot_bin_balances.lot_id", "lot_bin_balances.bin_id", "lot_bin_balances.store_id"],
        ),
        sa.ForeignKeyConstraint(
            ["maker_id"],
            ["users.id"],
        ),
        sa.ForeignKeyConstraint(
            ["reviewer_id"],
            ["users.id"],
        ),
        sa.PrimaryKeyConstraint("id"),
    )
    op.create_index(
        "ix_inventory_requests_store_id", "inventory_requests", ["store_id", "id"], unique=False
    )
    op.create_index(
        "uq_inventory_request_active_count",
        "inventory_requests",
        ["count_line_id"],
        unique=True,
        postgresql_where=sa.text("state IN ('PENDING','APPROVED') AND count_line_id IS NOT NULL"),
    )
    op.create_table(
        "inventory_damage_observations",
        sa.Column("id", sa.Uuid(), primary_key=True),
        sa.Column("store_id", sa.Uuid(), nullable=False),
        sa.Column("lot_id", sa.Uuid(), nullable=False),
        sa.Column("bin_id", sa.Uuid(), nullable=False),
        sa.Column("evidence_id", sa.Uuid(), nullable=False),
        sa.Column("actor_id", sa.Uuid(), sa.ForeignKey("users.id"), nullable=False),
        sa.Column("cause", sa.String(24), nullable=False),
        sa.Column("quantity", sa.BigInteger(), nullable=False),
        sa.Column("revision", sa.BigInteger(), nullable=False),
        sa.Column("reason", sa.String(500), nullable=False),
        sa.Column("deferred", sa.Boolean(), nullable=False),
        sa.Column("request_id", sa.Uuid(), nullable=False),
        sa.Column(
            "created_at", sa.DateTime(timezone=True), server_default=sa.func.now(), nullable=False
        ),
        sa.ForeignKeyConstraint(
            ["lot_id", "bin_id", "store_id"],
            ["lot_bin_balances.lot_id", "lot_bin_balances.bin_id", "lot_bin_balances.store_id"],
        ),
        sa.ForeignKeyConstraint(
            ["evidence_id", "store_id"], ["evidence_objects.id", "evidence_objects.store_id"]
        ),
        sa.CheckConstraint("quantity > 0 AND revision >= 1", name="ck_damage_observation_quantity"),
        sa.CheckConstraint(
            "cause IN ('DAMAGE','RECALL','OTHER')", name="ck_damage_observation_cause"
        ),
    )
    op.create_index(
        "ix_damage_observations_store_id", "inventory_damage_observations", ["store_id", "id"]
    )
    op.execute("""
        INSERT INTO lot_bin_balances (
            lot_id, bin_id, store_id, physical_on_hand, sellable_on_hand,
            reserved, picked_for_orders, blocked_on_hand
        )
        SELECT id, bin_id, store_id, physical_on_hand, sellable_on_hand,
               reserved, picked_for_orders, blocked_on_hand FROM lots
    """)
    op.execute("""
        INSERT INTO blocked_custody (lot_id, bin_id, cause, quantity)
        SELECT id, bin_id, blocked_cause, blocked_on_hand FROM lots WHERE blocked_on_hand > 0
    """)
    for table in (
        "stock_movement_details",
        "inventory_reconciliation_runs",
        "inventory_damage_observations",
    ):
        op.execute(f"""
            CREATE TRIGGER inventory_history_immutable
            BEFORE UPDATE OR DELETE OR TRUNCATE ON {table}
            FOR EACH STATEMENT EXECUTE FUNCTION reject_stock_movement_changes()
        """)
    op.execute("""
        CREATE FUNCTION protect_count_observation() RETURNS trigger LANGUAGE plpgsql AS $$
        DECLARE
            observation_fields text[] := ARRAY[
                'observed','discrepancy','evidence_id','remarks','observed_at'
            ];
        BEGIN
            IF TG_OP = 'UPDATE' AND OLD.observed IS NULL AND NEW.observed IS NOT NULL
                AND (to_jsonb(OLD) - observation_fields) = (to_jsonb(NEW) - observation_fields)
            THEN
                RETURN NEW;
            END IF;
            RAISE EXCEPTION 'Count observations are append-only' USING ERRCODE = '55000';
        END;
        $$;
    """)
    op.execute("""
        CREATE TRIGGER count_observation_immutable BEFORE UPDATE OR DELETE ON stock_count_lines
        FOR EACH ROW EXECUTE FUNCTION protect_count_observation()
    """)
    op.execute("""
        CREATE TRIGGER count_observation_no_truncate BEFORE TRUNCATE ON stock_count_lines
        FOR EACH STATEMENT EXECUTE FUNCTION reject_stock_movement_changes()
    """)


def downgrade() -> None:
    op.drop_index("ix_lots_store_expiry", table_name="lots")
    op.drop_index("ix_lots_store_sku", table_name="lots")
    op.execute("UPDATE lots SET status = 'HELD' WHERE safety_hold AND status = 'LIVE'")
    op.execute("""
        UPDATE lots SET blocked_cause = 'UNCLASSIFIED'
        WHERE blocked_cause IN ('SHORT_SHELF_LIFE','MISSING_EXPIRY','RECALL','RETURNED','MIXED')
    """)
    op.drop_constraint("ck_lots_blocked_cause", "lots", type_="check")
    op.create_check_constraint(
        "ck_lots_blocked_cause",
        "lots",
        "blocked_cause IN ('NONE', 'RECEIVING', 'AUTHENTICITY_HOLD', 'DAMAGE',"
        " 'EXPIRY', 'OTHER', 'UNCLASSIFIED')",
    )
    op.drop_table("inventory_damage_observations")
    op.drop_index(
        "uq_inventory_request_active_count",
        table_name="inventory_requests",
        postgresql_where=sa.text("state IN ('PENDING','APPROVED') AND count_line_id IS NOT NULL"),
    )
    op.drop_index("ix_inventory_requests_store_id", table_name="inventory_requests")
    op.drop_table("inventory_requests")
    op.drop_table("stock_movement_details")
    op.drop_table("stock_count_lines")
    op.drop_table("blocked_custody")
    op.drop_index("ix_lot_bins_store_bin", table_name="lot_bin_balances")
    op.drop_table("lot_bin_balances")
    op.drop_index("ix_inventory_exceptions_store_id", table_name="inventory_exceptions")
    op.drop_table("inventory_exceptions")
    op.drop_index("ix_count_sessions_store_id", table_name="stock_count_sessions")
    op.drop_table("stock_count_sessions")
    op.drop_index("ix_reconciliation_runs_store_time", table_name="inventory_reconciliation_runs")
    op.drop_table("inventory_reconciliation_runs")
    op.execute("DROP FUNCTION protect_count_observation()")
    op.drop_constraint("uq_lots_id_store", "lots", type_="unique")
    op.drop_column("lots", "safety_hold")
