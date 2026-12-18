"""Classify SKUs and record combo components without creating virtual stock."""

import sqlalchemy as sa

from alembic import op

revision = "0040_product_types"
down_revision = "0039_category_presentation"
branch_labels = None
depends_on = None


def upgrade():
    op.add_column(
        "skus", sa.Column("product_type", sa.String(24), nullable=False, server_default="STANDARD")
    )
    op.create_check_constraint(
        "ck_skus_product_type",
        "skus",
        "product_type IN ('STANDARD','MANUFACTURER_COMBO','CUSTOM_COMBO',"
        "'PROMOTIONAL_COMBO','PREASSEMBLED_COMBO')",
    )
    op.create_table(
        "sku_combo_components",
        sa.Column("combo_sku_id", sa.Uuid(), sa.ForeignKey("skus.id"), primary_key=True),
        sa.Column("component_sku_id", sa.Uuid(), sa.ForeignKey("skus.id"), primary_key=True),
        sa.Column("quantity", sa.Integer(), nullable=False),
        sa.Column("free_quantity", sa.Integer(), nullable=False, server_default="0"),
        sa.CheckConstraint("combo_sku_id <> component_sku_id", name="ck_combo_not_self"),
        sa.CheckConstraint(
            "quantity > 0 AND free_quantity >= 0 AND free_quantity <= quantity",
            name="ck_combo_component_qty",
        ),
    )


def downgrade():
    op.drop_table("sku_combo_components")
    op.drop_constraint("ck_skus_product_type", "skus", type_="check")
    op.drop_column("skus", "product_type")
