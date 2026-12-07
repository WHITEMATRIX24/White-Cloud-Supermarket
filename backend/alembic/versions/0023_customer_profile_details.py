"""Add a customer-owned display name and profile revision."""

import sqlalchemy as sa

from alembic import op

revision = "0023_customer_profile_details"
down_revision = "0022_business_operations"
branch_labels = None
depends_on = None


def upgrade() -> None:
    op.add_column("customer_profiles", sa.Column("display_name", sa.String(120), nullable=True))
    op.add_column(
        "customer_profiles", sa.Column("revision", sa.Integer(), server_default="1", nullable=False)
    )
    op.create_check_constraint("ck_customer_profile_revision", "customer_profiles", "revision > 0")


def downgrade() -> None:
    op.drop_constraint("ck_customer_profile_revision", "customer_profiles", type_="check")
    op.drop_column("customer_profiles", "revision")
    op.drop_column("customer_profiles", "display_name")
