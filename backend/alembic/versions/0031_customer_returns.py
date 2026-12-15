"""Post-delivery return custody, separate from the original order."""

import sqlalchemy as sa
from sqlalchemy.dialects.postgresql import JSONB

from alembic import op

revision = "0031_customer_returns"
down_revision = "0030_capacity_reschedule"
branch_labels = None
depends_on = None


def upgrade():
    op.create_table(
        "customer_returns",
        sa.Column("case_id", sa.Uuid(), sa.ForeignKey("support_cases.id"), primary_key=True),
        sa.Column("order_id", sa.Uuid(), sa.ForeignKey("orders.id"), nullable=False),
        sa.Column("state", sa.String(16), nullable=False),
        sa.Column("mode", sa.String(12), nullable=False),
        sa.Column("revision", sa.Integer(), nullable=False),
        sa.Column("lines", JSONB(), nullable=False),
        sa.Column("refund_cap_paise", sa.BigInteger(), nullable=False),
        sa.Column("rider_id", sa.Uuid(), sa.ForeignKey("users.id")),
        sa.Column("received_bin_id", sa.Uuid(), sa.ForeignKey("bins.id")),
        sa.Column("approved_by", sa.Uuid(), sa.ForeignKey("users.id"), nullable=False),
        sa.Column("received_by", sa.Uuid(), sa.ForeignKey("users.id")),
        sa.Column(
            "created_at", sa.DateTime(timezone=True), server_default=sa.func.now(), nullable=False
        ),
        sa.CheckConstraint(
            "state IN ('APPROVED','COLLECTED','RECEIVED','REVIEWED','CANCELLED')",
            name="ck_customer_return_state",
        ),
        sa.CheckConstraint(
            "mode IN ('PICKUP','DROPOFF') AND revision > 0 AND refund_cap_paise >= 0",
            name="ck_customer_return_fields",
        ),
    )
    op.create_index("ix_customer_returns_order_id", "customer_returns", ["order_id"])


def downgrade():
    op.execute("""
    DO $$ BEGIN IF EXISTS (SELECT 1 FROM customer_returns) THEN
      RAISE EXCEPTION 'Return custody history cannot be removed';
    END IF; END; $$
    """)
    op.drop_table("customer_returns")
