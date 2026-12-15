"""Structured customer selection and authorized no-collection returns."""

import sqlalchemy as sa
from sqlalchemy.dialects.postgresql import JSONB

from alembic import op

revision = "0032_return_completion"
down_revision = "0031_customer_returns"
branch_labels = None
depends_on = None


def upgrade():
    op.alter_column("customer_returns", "mode", type_=sa.String(16))
    op.add_column("support_cases", sa.Column("requested_items", JSONB(), nullable=True))
    op.drop_constraint("ck_customer_return_fields", "customer_returns", type_="check")
    op.create_check_constraint(
        "ck_customer_return_fields",
        "customer_returns",
        "mode IN ('PICKUP','DROPOFF','NO_COLLECTION') AND revision > 0 AND refund_cap_paise >= 0",
    )


def downgrade():
    op.drop_constraint("ck_customer_return_fields", "customer_returns", type_="check")
    op.create_check_constraint(
        "ck_customer_return_fields",
        "customer_returns",
        "mode IN ('PICKUP','DROPOFF') AND revision > 0 AND refund_cap_paise >= 0",
    )
    op.drop_column("support_cases", "requested_items")
    op.alter_column("customer_returns", "mode", type_=sa.String(12))
