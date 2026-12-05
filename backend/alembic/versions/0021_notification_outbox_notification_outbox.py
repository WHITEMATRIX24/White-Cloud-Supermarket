"""Add transactional outbox and SMS delivery accounting."""

from collections.abc import Sequence

import sqlalchemy as sa
from sqlalchemy.dialects import postgresql

from alembic import op

revision: str = "0021_notification_outbox"
down_revision: str | None = "0020_fulfilment_resolution"
branch_labels: str | Sequence[str] | None = None
depends_on: str | Sequence[str] | None = None


def upgrade() -> None:
    op.create_table(
        "notification_templates",
        sa.Column("id", sa.Uuid(), nullable=False),
        sa.Column("event_type", sa.String(length=48), nullable=False),
        sa.Column("channel", sa.String(length=8), nullable=False),
        sa.Column("revision", sa.Integer(), nullable=False),
        sa.Column("template_ref", sa.String(length=96), nullable=False),
        sa.Column("approved_by", sa.Uuid(), nullable=False),
        sa.Column(
            "approved_at",
            sa.DateTime(timezone=True),
            server_default=sa.text("now()"),
            nullable=False,
        ),
        sa.CheckConstraint(
            "revision > 0 AND channel IN ('SMS','PUSH','EMAIL')", name="ck_notification_template"
        ),
        sa.ForeignKeyConstraint(
            ["approved_by"],
            ["users.id"],
        ),
        sa.PrimaryKeyConstraint("id"),
        sa.UniqueConstraint(
            "event_type", "channel", "revision", name="uq_notification_template_revision"
        ),
    )
    op.create_table(
        "notification_preferences",
        sa.Column("customer_id", sa.Uuid(), nullable=False),
        sa.Column("channel", sa.String(length=8), nullable=False),
        sa.Column(
            "optional_enabled", sa.Boolean(), server_default=sa.text("false"), nullable=False
        ),
        sa.CheckConstraint(
            "channel IN ('SMS','PUSH','EMAIL')", name="ck_notification_preference_channel"
        ),
        sa.ForeignKeyConstraint(
            ["customer_id"],
            ["customer_profiles.user_id"],
        ),
        sa.PrimaryKeyConstraint("customer_id", "channel"),
    )
    op.create_table(
        "outbox_events",
        sa.Column("id", sa.Uuid(), nullable=False),
        sa.Column("aggregate_type", sa.String(length=24), nullable=False),
        sa.Column("aggregate_id", sa.Uuid(), nullable=False),
        sa.Column("version", sa.Integer(), nullable=False),
        sa.Column("event_type", sa.String(length=48), nullable=False),
        sa.Column("store_id", sa.Uuid(), nullable=False),
        sa.Column("customer_id", sa.Uuid(), nullable=False),
        sa.Column("payload", postgresql.JSONB(astext_type=sa.Text()), nullable=False),
        sa.Column(
            "created_at",
            sa.DateTime(timezone=True),
            server_default=sa.text("now()"),
            nullable=False,
        ),
        sa.Column("state", sa.String(length=8), server_default="PENDING", nullable=False),
        sa.Column("attempts", sa.Integer(), server_default="0", nullable=False),
        sa.Column("replays", sa.Integer(), server_default="0", nullable=False),
        sa.Column(
            "next_at", sa.DateTime(timezone=True), server_default=sa.text("now()"), nullable=False
        ),
        sa.Column("lease_id", sa.Uuid(), nullable=True),
        sa.Column("leased_until", sa.DateTime(timezone=True), nullable=True),
        sa.Column("finished_at", sa.DateTime(timezone=True), nullable=True),
        sa.Column("last_error", sa.String(length=64), nullable=True),
        sa.CheckConstraint(
            "version > 0 AND attempts >= 0 AND replays >= 0"
            " AND state IN ('PENDING','LEASED','DONE','DEAD')"
            " AND ((state = 'LEASED') = (lease_id IS NOT NULL AND leased_until IS NOT NULL))",
            name="ck_outbox_state",
        ),
        sa.ForeignKeyConstraint(
            ["customer_id"],
            ["customer_profiles.user_id"],
        ),
        sa.ForeignKeyConstraint(
            ["store_id"],
            ["stores.id"],
        ),
        sa.PrimaryKeyConstraint("id"),
        sa.UniqueConstraint(
            "aggregate_type", "aggregate_id", "version", "event_type", name="uq_outbox_event"
        ),
    )
    op.create_index("ix_outbox_due", "outbox_events", ["state", "next_at"], unique=False)
    op.create_table(
        "notification_records",
        sa.Column("id", sa.Uuid(), nullable=False),
        sa.Column("event_id", sa.Uuid(), nullable=False),
        sa.Column("template_id", sa.Uuid(), nullable=False),
        sa.Column("channel", sa.String(length=8), nullable=False),
        sa.Column("provider", sa.String(length=16), nullable=False),
        sa.Column("provider_reference", sa.String(length=128), nullable=True),
        sa.Column("state", sa.String(length=12), server_default="PENDING", nullable=False),
        sa.CheckConstraint(
            "state IN ('PENDING','SUBMITTED','DELIVERED','FAILED','REVIEW')",
            name="ck_notification_state",
        ),
        sa.ForeignKeyConstraint(
            ["event_id"],
            ["outbox_events.id"],
        ),
        sa.ForeignKeyConstraint(
            ["template_id"],
            ["notification_templates.id"],
        ),
        sa.PrimaryKeyConstraint("id"),
        sa.UniqueConstraint("event_id", "channel", name="uq_notification_event_channel"),
        sa.UniqueConstraint(
            "provider", "provider_reference", name="uq_notification_provider_reference"
        ),
    )
    op.create_table(
        "notification_attempts",
        sa.Column("id", sa.Uuid(), nullable=False),
        sa.Column("notification_id", sa.Uuid(), nullable=False),
        sa.Column("number", sa.Integer(), nullable=False),
        sa.Column("outcome", sa.String(length=24), nullable=False),
        sa.Column("error_code", sa.String(length=64), nullable=True),
        sa.Column(
            "created_at",
            sa.DateTime(timezone=True),
            server_default=sa.text("now()"),
            nullable=False,
        ),
        sa.CheckConstraint("number > 0", name="ck_notification_attempt_number"),
        sa.ForeignKeyConstraint(
            ["notification_id"],
            ["notification_records.id"],
        ),
        sa.PrimaryKeyConstraint("id"),
        sa.UniqueConstraint("notification_id", "number", name="uq_notification_attempt_number"),
    )
    for table in ("notification_templates", "notification_attempts"):
        op.execute(f"""
            CREATE TRIGGER notifications_append_only BEFORE UPDATE OR DELETE OR TRUNCATE ON {table}
            FOR EACH STATEMENT EXECUTE FUNCTION reject_stock_movement_changes()
        """)
    for table, allowed in (
        (
            "outbox_events",
            "'state','attempts','replays','next_at','lease_id','leased_until','finished_at','last_error'",
        ),
        ("notification_records", "'state','provider_reference'"),
    ):
        op.execute(f"""
            CREATE TRIGGER notifications_immutable BEFORE UPDATE OR DELETE ON {table}
            FOR EACH ROW EXECUTE FUNCTION protect_commerce_snapshot({allowed})
        """)
        op.execute(f"""
            CREATE TRIGGER notifications_no_truncate BEFORE TRUNCATE ON {table}
            FOR EACH STATEMENT EXECUTE FUNCTION reject_stock_movement_changes()
        """)


def downgrade() -> None:
    op.execute("""
        DO $$
        BEGIN
            IF EXISTS (SELECT 1 FROM outbox_events)
                OR EXISTS (SELECT 1 FROM notification_templates)
                OR EXISTS (SELECT 1 FROM notification_preferences)
            THEN
                RAISE EXCEPTION 'Notification downgrade would remove history or preferences';
            END IF;
        END;
        $$;
    """)
    op.drop_table("notification_attempts")
    op.drop_table("notification_records")
    op.drop_index("ix_outbox_due", table_name="outbox_events")
    op.drop_table("outbox_events")
    op.drop_table("notification_preferences")
    op.drop_table("notification_templates")
