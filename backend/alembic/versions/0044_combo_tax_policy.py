"""Explicitly configure local tax-inclusive component pricing policy."""

import sqlalchemy as sa

from alembic import op

revision = "0044_combo_tax_policy"
down_revision = "0043_assembly_batches"
branch_labels = None
depends_on = None


def upgrade():
    op.add_column(
        "skus",
        sa.Column("combo_tax_mode", sa.String(32), nullable=False, server_default="ZERO_ONLY"),
    )
    op.add_column("skus", sa.Column("combo_tax_review_ref", sa.String(120)))
    op.create_check_constraint(
        "ck_combo_tax_mode",
        "skus",
        "(combo_tax_mode = 'ZERO_ONLY' AND combo_tax_review_ref IS NULL) OR "
        "(combo_tax_mode = 'PER_COMPONENT_INCLUSIVE' AND product_type = 'CUSTOM_COMBO' "
        "AND combo_tax_review_ref IS NOT NULL AND btrim(combo_tax_review_ref) <> '')",
    )


def downgrade():
    op.drop_constraint("ck_combo_tax_mode", "skus", type_="check")
    op.drop_column("skus", "combo_tax_review_ref")
    op.drop_column("skus", "combo_tax_mode")
