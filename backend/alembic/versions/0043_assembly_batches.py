"""Trace local preassembly without inventing external receipts."""

import sqlalchemy as sa

from alembic import op

revision = "0043_assembly_batches"
down_revision = "0042_order_combo_group"
branch_labels = None
depends_on = None


def upgrade():
    op.create_table(
        "assembly_batches",
        sa.Column("id", sa.Uuid(), primary_key=True),
        sa.Column("store_id", sa.Uuid(), sa.ForeignKey("stores.id"), nullable=False),
        sa.Column("actor_id", sa.Uuid(), sa.ForeignKey("users.id"), nullable=False),
        sa.Column("quantity", sa.Integer(), nullable=False),
        sa.Column("reversed_at", sa.DateTime(timezone=True)),
        sa.Column(
            "created_at", sa.DateTime(timezone=True), nullable=False, server_default=sa.func.now()
        ),
        sa.UniqueConstraint("id", "store_id", name="uq_assembly_store"),
        sa.CheckConstraint("quantity > 0", name="ck_assembly_quantity"),
    )
    op.add_column("lots", sa.Column("assembly_id", sa.Uuid()))
    op.alter_column("lots", "stock_receipt_id", nullable=True)
    op.create_foreign_key(
        "fk_lot_assembly_store",
        "lots",
        "assembly_batches",
        ["assembly_id", "store_id"],
        ["id", "store_id"],
    )
    op.create_unique_constraint("uq_lot_assembly", "lots", ["assembly_id"])
    op.create_check_constraint(
        "ck_lot_origin", "lots", "(stock_receipt_id IS NULL) <> (assembly_id IS NULL)"
    )
    op.create_table(
        "assembly_inputs",
        sa.Column("assembly_id", sa.Uuid(), primary_key=True),
        sa.Column("lot_id", sa.Uuid(), primary_key=True),
        sa.Column("bin_id", sa.Uuid(), primary_key=True),
        sa.Column("store_id", sa.Uuid(), nullable=False),
        sa.Column("quantity", sa.Integer(), nullable=False),
        sa.ForeignKeyConstraint(
            ["lot_id", "bin_id", "store_id"],
            ["lot_bin_balances.lot_id", "lot_bin_balances.bin_id", "lot_bin_balances.store_id"],
        ),
        sa.ForeignKeyConstraint(
            ["assembly_id", "store_id"], ["assembly_batches.id", "assembly_batches.store_id"]
        ),
        sa.CheckConstraint("quantity > 0", name="ck_assembly_input_quantity"),
    )


def downgrade():
    op.alter_column("lots", "stock_receipt_id", nullable=False)
    op.drop_table("assembly_inputs")
    op.drop_constraint("ck_lot_origin", "lots", type_="check")
    op.drop_constraint("uq_lot_assembly", "lots", type_="unique")
    op.drop_constraint("fk_lot_assembly_store", "lots", type_="foreignkey")
    op.drop_column("lots", "assembly_id")
    op.drop_table("assembly_batches")
