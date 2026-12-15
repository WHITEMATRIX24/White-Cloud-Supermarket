"""Add session-scoped push registrations, inbox and independent delivery queue."""

import sqlalchemy as sa

from alembic import op

revision = "0036_push_notifications"
down_revision = "0035_damage_disposal"
branch_labels = None
depends_on = None


def upgrade():
    op.create_table(
        "push_devices",
        sa.Column("token_hash", sa.String(64), primary_key=True),
        sa.Column("token", sa.String(4096), nullable=False),
        sa.Column("user_id", sa.Uuid(), sa.ForeignKey("users.id"), nullable=False),
        sa.Column(
            "session_id", sa.Uuid(), sa.ForeignKey("auth_sessions.id"), nullable=False, unique=True
        ),
        sa.Column("app", sa.String(8), nullable=False),
        sa.Column("updated_at", sa.DateTime(timezone=True), nullable=False),
        sa.CheckConstraint("app IN ('CUSTOMER','STAFF')", name="ck_push_device_app"),
    )
    op.create_index("ix_push_device_user", "push_devices", ["user_id"])
    op.create_table(
        "inbox_notices",
        sa.Column("id", sa.Uuid(), primary_key=True),
        sa.Column("user_id", sa.Uuid(), sa.ForeignKey("users.id"), nullable=False),
        sa.Column("store_id", sa.Uuid(), sa.ForeignKey("stores.id"), nullable=False),
        sa.Column("app", sa.String(8), nullable=False),
        sa.Column("source_key", sa.String(180), nullable=False),
        sa.Column("event_type", sa.String(48), nullable=False),
        sa.Column("reference", sa.String(100), nullable=False),
        sa.Column("resource_id", sa.Uuid()),
        sa.Column(
            "created_at", sa.DateTime(timezone=True), nullable=False, server_default=sa.func.now()
        ),
        sa.Column("read_at", sa.DateTime(timezone=True)),
        sa.Column("fanout_at", sa.DateTime(timezone=True)),
        sa.UniqueConstraint("user_id", "source_key", name="uq_inbox_notice_source"),
        sa.CheckConstraint("app IN ('CUSTOMER','STAFF')", name="ck_inbox_notice_app"),
    )
    op.create_index("ix_inbox_notice_user_time", "inbox_notices", ["user_id", "created_at", "id"])
    op.create_index("ix_inbox_notice_fanout", "inbox_notices", ["fanout_at", "created_at"])
    op.create_table(
        "push_deliveries",
        sa.Column("id", sa.Uuid(), primary_key=True),
        sa.Column("notice_id", sa.Uuid(), sa.ForeignKey("inbox_notices.id"), nullable=False),
        sa.Column("token_hash", sa.String(64), nullable=False),
        sa.Column("session_id", sa.Uuid(), sa.ForeignKey("auth_sessions.id"), nullable=False),
        sa.Column("state", sa.String(8), nullable=False, server_default="PENDING"),
        sa.Column("attempts", sa.Integer(), nullable=False, server_default="0"),
        sa.Column(
            "next_at", sa.DateTime(timezone=True), nullable=False, server_default=sa.func.now()
        ),
        sa.Column("lease_id", sa.Uuid()),
        sa.Column("leased_until", sa.DateTime(timezone=True)),
        sa.Column("provider_reference", sa.String(256)),
        sa.Column("last_error", sa.String(64)),
        sa.Column("finished_at", sa.DateTime(timezone=True)),
        sa.UniqueConstraint("notice_id", "token_hash", name="uq_push_delivery_target"),
        sa.CheckConstraint(
            "state IN ('PENDING','LEASED','ACCEPTED','FAILED','SKIPPED') AND attempts >= 0"
            " AND ((state = 'LEASED') = (lease_id IS NOT NULL AND leased_until IS NOT NULL))",
            name="ck_push_delivery_state",
        ),
    )
    op.create_index("ix_push_delivery_due", "push_deliveries", ["state", "next_at"])
    # Preserve historical customer inbox without sending historical notifications.
    op.execute("""INSERT INTO inbox_notices
      (id,user_id,store_id,app,source_key,event_type,reference,resource_id,created_at,fanout_at)
      SELECT id,customer_id,store_id,'CUSTOMER',
        aggregate_type || ':' || aggregate_id || ':' || version || ':' || event_type,
        event_type, left(coalesce(payload->>'public_ref',''),100),
        CASE WHEN aggregate_type='order' THEN aggregate_id ELSE NULL END,created_at,now()
      FROM outbox_events WHERE event_type IN
      ('DELIVERY_RESCHEDULED','ORDER_CONFIRMED','ORDER_DISPATCHED','DELIVERY_FAILED',
       'ORDER_CANCELLED','PAYMENT_PAID','REFUND_INITIATED','REFUND_SETTLED')""")


def downgrade():
    op.drop_table("push_deliveries")
    op.drop_table("inbox_notices")
    op.drop_table("push_devices")
