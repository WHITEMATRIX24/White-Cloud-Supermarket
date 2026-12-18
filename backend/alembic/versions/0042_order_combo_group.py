"""Distinguish direct purchases and component purchases in an order."""

import sqlalchemy as sa

from alembic import op

revision = "0042_order_combo_group"
down_revision = "0041_combo_recipe_revision"
branch_labels = None
depends_on = None


def upgrade():
    op.add_column("order_items", sa.Column("combo_sku_id", sa.Uuid(), sa.ForeignKey("skus.id")))
    op.add_column("order_items", sa.Column("combo_name", sa.String(200)))
    op.drop_constraint("uq_order_item_sku", "order_items", type_="unique")
    op.create_index(
        "uq_order_item_direct_sku",
        "order_items",
        ["order_id", "sku_id"],
        unique=True,
        postgresql_where=sa.text("combo_sku_id IS NULL"),
    )
    op.create_index(
        "uq_order_item_combo_sku",
        "order_items",
        ["order_id", "sku_id", "combo_sku_id"],
        unique=True,
        postgresql_where=sa.text("combo_sku_id IS NOT NULL"),
    )
    op.create_check_constraint(
        "ck_order_item_combo_pair", "order_items", "(combo_sku_id IS NULL) = (combo_name IS NULL)"
    )


def downgrade():
    op.create_unique_constraint("uq_order_item_sku", "order_items", ["order_id", "sku_id"])
    op.drop_constraint("ck_order_item_combo_pair", "order_items", type_="check")
    op.drop_index("uq_order_item_combo_sku", table_name="order_items")
    op.drop_index("uq_order_item_direct_sku", table_name="order_items")
    op.drop_column("order_items", "combo_name")
    op.drop_column("order_items", "combo_sku_id")
