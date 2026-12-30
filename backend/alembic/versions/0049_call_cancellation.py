"""Record a call ending early without modifying the original session deadline."""

import sqlalchemy as sa

from alembic import op

revision = "0049_call_cancellation"
down_revision = "0048_combo_mrp"
branch_labels = None
depends_on = None


def upgrade():
    op.create_table(
        "assisted_session_cancellations",
        sa.Column(
            "session_id", sa.Uuid(), sa.ForeignKey("assisted_order_sessions.id"), primary_key=True
        ),
        sa.Column("cancelled_at", sa.DateTime(timezone=True), nullable=False),
    )
    op.execute("""
        CREATE TRIGGER assisted_cancellation_immutable
        BEFORE UPDATE OR DELETE OR TRUNCATE ON assisted_session_cancellations
        FOR EACH STATEMENT EXECUTE FUNCTION reject_stock_movement_changes()
    """)


def downgrade():
    op.execute("""
        DO $$
        BEGIN
            IF EXISTS (SELECT 1 FROM assisted_session_cancellations) THEN
                RAISE EXCEPTION 'Cannot reopen cancelled sessions';
            END IF;
        END $$
    """)
    op.drop_table("assisted_session_cancellations")
