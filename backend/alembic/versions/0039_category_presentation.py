"""Shared customer-facing category presentation."""

import sqlalchemy as sa

from alembic import op

revision = "0039_category_presentation"
down_revision = "0038_staff_availability"
branch_labels = None
depends_on = None


def upgrade():
    op.add_column("categories", sa.Column("image_checksum", sa.String(64), nullable=True))
    op.add_column("categories", sa.Column("icon_key", sa.String(24), nullable=True))
    op.add_column("categories", sa.Column("display_order", sa.Integer(), nullable=True))
    op.add_column(
        "categories",
        sa.Column("presentation_revision", sa.Integer(), nullable=False, server_default="0"),
    )
    op.create_check_constraint(
        "ck_category_presentation_order",
        "categories",
        "display_order IS NULL OR display_order BETWEEN 0 AND 10000",
    )


def downgrade():
    op.drop_constraint("ck_category_presentation_order", "categories", type_="check")
    for column in ("presentation_revision", "display_order", "icon_key", "image_checksum"):
        op.drop_column("categories", column)
