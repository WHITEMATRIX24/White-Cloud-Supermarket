"""Add an optimistic revision counter for draft combo recipes."""

import sqlalchemy as sa

from alembic import op

revision = "0041_combo_recipe_revision"
down_revision = "0040_product_types"
branch_labels = None
depends_on = None


def upgrade():
    op.add_column(
        "skus", sa.Column("combo_revision", sa.Integer(), nullable=False, server_default="0")
    )


def downgrade():
    op.drop_column("skus", "combo_revision")
