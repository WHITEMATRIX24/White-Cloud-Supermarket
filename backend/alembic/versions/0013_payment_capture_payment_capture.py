"""Add hosted payment attempts, immutable captures, reconciliation, and refunds."""

from collections.abc import Sequence

import sqlalchemy as sa

from alembic import op

revision: str = "0013_payment_capture"
down_revision: str | None = "0012_commerce_foundation"
branch_labels: str | Sequence[str] | None = None
depends_on: str | Sequence[str] | None = None


def upgrade() -> None:
    op.create_table(
        "payment_attempts",
        sa.Column("id", sa.Uuid(), nullable=False),
        sa.Column("order_id", sa.Uuid(), nullable=False),
        sa.Column("request_id", sa.Uuid(), nullable=False),
        sa.Column("provider", sa.String(length=24), nullable=False),
        sa.Column("remote_link_id", sa.String(length=96), nullable=True),
        sa.Column("hosted_url", sa.String(length=512), nullable=True),
        sa.Column("expires_at", sa.DateTime(timezone=True), nullable=False),
        sa.Column("checked_at", sa.DateTime(timezone=True), nullable=True),
        sa.Column(
            "created_at",
            sa.DateTime(timezone=True),
            server_default=sa.text("now()"),
            nullable=False,
        ),
        sa.ForeignKeyConstraint(
            ["order_id"],
            ["orders.id"],
        ),
        sa.PrimaryKeyConstraint("id"),
        sa.UniqueConstraint("id", "provider", "order_id", name="uq_payment_attempt_scope"),
        sa.UniqueConstraint("order_id", "request_id", name="uq_payment_attempt_request"),
        sa.UniqueConstraint("provider", "remote_link_id", name="uq_payment_attempt_provider_link"),
    )
    op.create_table(
        "payment_captures",
        sa.Column("id", sa.Uuid(), nullable=False),
        sa.Column("attempt_id", sa.Uuid(), nullable=False),
        sa.Column("order_id", sa.Uuid(), nullable=False),
        sa.Column("provider", sa.String(length=24), nullable=False),
        sa.Column("remote_payment_id", sa.String(length=96), nullable=False),
        sa.Column("amount_paise", sa.BigInteger(), nullable=False),
        sa.Column("currency", sa.String(length=3), nullable=False),
        sa.Column("outcome", sa.String(length=64), nullable=False),
        sa.Column("recorded_at", sa.DateTime(timezone=True), nullable=False),
        sa.CheckConstraint("amount_paise > 0", name="ck_payment_capture_amount"),
        sa.ForeignKeyConstraint(
            ["attempt_id", "provider", "order_id"],
            ["payment_attempts.id", "payment_attempts.provider", "payment_attempts.order_id"],
        ),
        sa.PrimaryKeyConstraint("id"),
        sa.UniqueConstraint("provider", "remote_payment_id", name="uq_payment_provider_capture"),
    )
    op.create_index(
        "uq_confirming_capture",
        "payment_captures",
        ["order_id"],
        unique=True,
        postgresql_where=sa.text("outcome = 'CONFIRMED'"),
    )
    op.create_table(
        "payment_events",
        sa.Column("id", sa.Uuid(), nullable=False),
        sa.Column("provider", sa.String(length=24), nullable=False),
        sa.Column("event_id", sa.String(length=128), nullable=False),
        sa.Column("payload_digest", sa.String(length=64), nullable=False),
        sa.Column("event_type", sa.String(length=48), nullable=False),
        sa.Column("attempt_id", sa.Uuid(), nullable=True),
        sa.Column("capture_id", sa.Uuid(), nullable=True),
        sa.Column("outcome", sa.String(length=64), nullable=False),
        sa.Column(
            "received_at",
            sa.DateTime(timezone=True),
            server_default=sa.text("now()"),
            nullable=False,
        ),
        sa.ForeignKeyConstraint(
            ["attempt_id"],
            ["payment_attempts.id"],
        ),
        sa.ForeignKeyConstraint(
            ["capture_id"],
            ["payment_captures.id"],
        ),
        sa.PrimaryKeyConstraint("id"),
        sa.UniqueConstraint("provider", "event_id", name="uq_payment_provider_event"),
    )
    op.create_table(
        "payment_refund_requests",
        sa.Column("id", sa.Uuid(), nullable=False),
        sa.Column("capture_id", sa.Uuid(), nullable=False),
        sa.Column("request_id", sa.Uuid(), nullable=False),
        sa.Column("amount_paise", sa.BigInteger(), nullable=False),
        sa.Column("reason", sa.String(length=64), nullable=False),
        sa.Column("state", sa.String(length=16), server_default="REQUESTED", nullable=False),
        sa.Column(
            "created_at",
            sa.DateTime(timezone=True),
            server_default=sa.text("now()"),
            nullable=False,
        ),
        sa.CheckConstraint(
            "state IN ('REQUESTED','PROCESSING','SETTLED','REVIEW')", name="ck_payment_refund_state"
        ),
        sa.CheckConstraint("amount_paise > 0", name="ck_payment_refund_amount"),
        sa.ForeignKeyConstraint(
            ["capture_id"],
            ["payment_captures.id"],
        ),
        sa.PrimaryKeyConstraint("id"),
        sa.UniqueConstraint("capture_id", "request_id", name="uq_payment_refund_request"),
    )
    op.create_index(
        op.f("ix_payment_refund_requests_capture_id"),
        "payment_refund_requests",
        ["capture_id"],
        unique=False,
    )
    op.create_index(
        "uq_payment_refund_processing",
        "payment_refund_requests",
        ["capture_id"],
        unique=True,
        postgresql_where=sa.text("state = 'PROCESSING'"),
    )
    op.create_table(
        "payment_refund_attempts",
        sa.Column(
            "refund_id", sa.Uuid(), sa.ForeignKey("payment_refund_requests.id"), primary_key=True
        ),
        sa.Column("provider", sa.String(length=24), nullable=False),
        sa.Column("remote_refund_id", sa.String(length=96), nullable=True),
        sa.Column("tries", sa.Integer(), nullable=False),
        sa.Column("last_tried_at", sa.DateTime(timezone=True), nullable=False),
        sa.Column("provider_status", sa.String(length=16), nullable=True),
        sa.Column("last_error", sa.String(length=64), nullable=True),
        sa.CheckConstraint("tries > 0", name="ck_payment_refund_attempt_tries"),
        sa.UniqueConstraint("provider", "remote_refund_id", name="uq_payment_provider_refund"),
    )
    op.create_table(
        "payment_reconciliation_runs",
        sa.Column("id", sa.Uuid(), primary_key=True),
        sa.Column(
            "payment_attempt_id", sa.Uuid(), sa.ForeignKey("payment_attempts.id"), nullable=False
        ),
        sa.Column("outcome", sa.String(length=64), nullable=False),
        sa.Column("capture_count", sa.Integer(), nullable=False),
        sa.Column("checked_at", sa.DateTime(timezone=True), nullable=False),
    )
    op.create_index(
        "ix_payment_reconciliation_runs_payment_attempt_id",
        "payment_reconciliation_runs",
        ["payment_attempt_id"],
    )
    for table in ("payment_captures", "payment_events", "payment_reconciliation_runs"):
        op.execute(f"""
            CREATE TRIGGER payments_append_only BEFORE UPDATE OR DELETE OR TRUNCATE ON {table}
            FOR EACH STATEMENT EXECUTE FUNCTION reject_stock_movement_changes()
        """)
    for table, arguments in (
        ("payment_refund_requests", "'state'"),
        ("payment_attempts", "'remote_link_id','hosted_url','checked_at'"),
    ):
        op.execute(f"""
            CREATE TRIGGER payments_immutable BEFORE UPDATE OR DELETE ON {table}
            FOR EACH ROW EXECUTE FUNCTION protect_commerce_snapshot({arguments})
        """)
        op.execute(f"""
            CREATE TRIGGER payments_no_truncate BEFORE TRUNCATE ON {table}
            FOR EACH STATEMENT EXECUTE FUNCTION reject_stock_movement_changes()
        """)


def downgrade() -> None:
    op.execute("""
        DO $$
        BEGIN
            IF EXISTS (SELECT 1 FROM payment_attempts) OR EXISTS (SELECT 1 FROM payment_events) THEN
                RAISE EXCEPTION 'Payment downgrade would remove payment history';
            END IF;
        END;
        $$;
    """)
    op.drop_table("payment_reconciliation_runs")
    op.drop_table("payment_refund_attempts")
    op.drop_index(
        "uq_payment_refund_processing",
        table_name="payment_refund_requests",
        postgresql_where=sa.text("state = 'PROCESSING'"),
    )
    op.drop_index(
        op.f("ix_payment_refund_requests_capture_id"), table_name="payment_refund_requests"
    )
    op.drop_table("payment_refund_requests")
    op.drop_table("payment_events")
    op.drop_index(
        "uq_confirming_capture",
        table_name="payment_captures",
        postgresql_where=sa.text("outcome = 'CONFIRMED'"),
    )
    op.drop_table("payment_captures")
    op.drop_table("payment_attempts")
