"""Create inventory receiving and the append-only stock ledger."""

import sqlalchemy as sa

from alembic import op

revision = "0006_inventory_receiving"
down_revision = "0005_catalogue_base"
branch_labels = None
depends_on = None

BUCKET_EQUATION = (
    "physical_on_hand = sellable_on_hand + picked_for_orders + blocked_on_hand"
    " AND blocked_on_hand >= 0 AND picked_for_orders >= 0"
    " AND reserved >= 0 AND reserved <= sellable_on_hand"
)


def upgrade() -> None:
    op.create_table(
        "bins",
        sa.Column("id", sa.Uuid(), nullable=False),
        sa.Column("store_id", sa.Uuid(), nullable=False),
        sa.Column("code", sa.String(length=64), nullable=False),
        sa.Column("is_active", sa.Boolean(), server_default=sa.text("true"), nullable=False),
        sa.ForeignKeyConstraint(
            ["store_id"],
            ["stores.id"],
        ),
        sa.PrimaryKeyConstraint("id"),
        sa.UniqueConstraint("id", "store_id", name="uq_bins_id_store"),
        sa.UniqueConstraint("store_id", "code", name="uq_bins_store_code"),
    )
    op.create_table(
        "stock_receipts",
        sa.Column("id", sa.Uuid(), nullable=False),
        sa.Column("store_id", sa.Uuid(), nullable=False),
        sa.Column("supplier_id", sa.Uuid(), nullable=False),
        sa.Column("received_by", sa.Uuid(), nullable=False),
        sa.Column("supplier_invoice_ref", sa.String(length=120), nullable=True),
        sa.Column("client_event_id", sa.Uuid(), nullable=False),
        sa.Column("request_fingerprint", sa.String(length=64), nullable=False),
        sa.Column(
            "received_at",
            sa.DateTime(timezone=True),
            server_default=sa.text("now()"),
            nullable=False,
        ),
        sa.ForeignKeyConstraint(
            ["received_by"],
            ["users.id"],
        ),
        sa.ForeignKeyConstraint(
            ["store_id"],
            ["stores.id"],
        ),
        sa.ForeignKeyConstraint(
            ["supplier_id"],
            ["suppliers.id"],
        ),
        sa.PrimaryKeyConstraint("id"),
        sa.UniqueConstraint("id", "store_id", name="uq_stock_receipts_id_store"),
        sa.UniqueConstraint("store_id", "client_event_id", name="uq_stock_receipts_client_event"),
    )
    op.create_table(
        "store_inventory",
        sa.Column("store_id", sa.Uuid(), nullable=False),
        sa.Column("sku_id", sa.Uuid(), nullable=False),
        sa.Column("version", sa.BigInteger(), server_default="1", nullable=False),
        sa.Column("physical_on_hand", sa.BigInteger(), server_default="0", nullable=False),
        sa.Column("sellable_on_hand", sa.BigInteger(), server_default="0", nullable=False),
        sa.Column("reserved", sa.BigInteger(), server_default="0", nullable=False),
        sa.Column("picked_for_orders", sa.BigInteger(), server_default="0", nullable=False),
        sa.Column("blocked_on_hand", sa.BigInteger(), server_default="0", nullable=False),
        sa.CheckConstraint(
            BUCKET_EQUATION,
            name="ck_store_inventory_buckets",
        ),
        sa.ForeignKeyConstraint(
            ["sku_id"],
            ["skus.id"],
        ),
        sa.ForeignKeyConstraint(
            ["store_id"],
            ["stores.id"],
        ),
        sa.PrimaryKeyConstraint("store_id", "sku_id"),
    )
    op.create_table(
        "lots",
        sa.Column("id", sa.Uuid(), nullable=False),
        sa.Column("stock_receipt_id", sa.Uuid(), nullable=False),
        sa.Column("line_number", sa.Integer(), nullable=False),
        sa.Column("store_id", sa.Uuid(), nullable=False),
        sa.Column("sku_id", sa.Uuid(), nullable=False),
        sa.Column("bin_id", sa.Uuid(), nullable=False),
        sa.Column("product_version_id", sa.Uuid(), nullable=False),
        sa.Column("label_version_id", sa.Uuid(), nullable=False),
        sa.Column("batch_no", sa.String(length=100), nullable=False),
        sa.Column("manufactured_on", sa.Date(), nullable=True),
        sa.Column("expires_on", sa.Date(), nullable=True),
        sa.Column("pack_mrp_paise", sa.BigInteger(), nullable=False),
        sa.Column("status", sa.String(length=16), server_default="PENDING", nullable=False),
        sa.Column("physical_on_hand", sa.BigInteger(), server_default="0", nullable=False),
        sa.Column("sellable_on_hand", sa.BigInteger(), server_default="0", nullable=False),
        sa.Column("reserved", sa.BigInteger(), server_default="0", nullable=False),
        sa.Column("picked_for_orders", sa.BigInteger(), server_default="0", nullable=False),
        sa.Column("blocked_on_hand", sa.BigInteger(), server_default="0", nullable=False),
        sa.CheckConstraint(
            "status IN ('PENDING', 'LIVE', 'HELD', 'EXPIRED', 'REJECTED')", name="ck_lots_status"
        ),
        sa.CheckConstraint("line_number > 0", name="ck_lots_receipt_line"),
        sa.CheckConstraint("manufactured_on <= expires_on", name="ck_lots_date_order"),
        sa.CheckConstraint("pack_mrp_paise >= 0", name="ck_lots_pack_mrp"),
        sa.CheckConstraint(
            BUCKET_EQUATION,
            name="ck_lots_buckets",
        ),
        sa.ForeignKeyConstraint(
            ["bin_id", "store_id"],
            ["bins.id", "bins.store_id"],
        ),
        sa.ForeignKeyConstraint(
            ["label_version_id", "sku_id"],
            ["product_label_versions.id", "product_label_versions.sku_id"],
        ),
        sa.ForeignKeyConstraint(
            ["product_version_id", "sku_id"],
            ["product_versions.id", "product_versions.sku_id"],
        ),
        sa.ForeignKeyConstraint(
            ["stock_receipt_id", "store_id"],
            ["stock_receipts.id", "stock_receipts.store_id"],
        ),
        sa.ForeignKeyConstraint(
            ["store_id", "sku_id"],
            ["store_inventory.store_id", "store_inventory.sku_id"],
        ),
        sa.PrimaryKeyConstraint("id"),
        sa.UniqueConstraint("stock_receipt_id", "line_number", name="uq_lots_receipt_line"),
    )
    op.create_table(
        "stock_movements",
        sa.Column("id", sa.Uuid(), nullable=False),
        sa.Column("lot_id", sa.Uuid(), nullable=False),
        sa.Column("operation_id", sa.Uuid(), nullable=False),
        sa.Column("sequence", sa.Integer(), nullable=False),
        sa.Column("actor_user_id", sa.Uuid(), nullable=True),
        sa.Column("kind", sa.String(length=32), nullable=False),
        sa.Column("reason", sa.String(length=80), nullable=False),
        sa.Column(
            "occurred_at",
            sa.DateTime(timezone=True),
            server_default=sa.text("now()"),
            nullable=False,
        ),
        sa.Column("physical_delta", sa.BigInteger(), server_default="0", nullable=False),
        sa.Column("sellable_delta", sa.BigInteger(), server_default="0", nullable=False),
        sa.Column("reserved_delta", sa.BigInteger(), server_default="0", nullable=False),
        sa.Column("picked_delta", sa.BigInteger(), server_default="0", nullable=False),
        sa.Column("blocked_delta", sa.BigInteger(), server_default="0", nullable=False),
        sa.CheckConstraint(
            "physical_delta = sellable_delta + picked_delta + blocked_delta",
            name="ck_stock_movement_deltas",
        ),
        sa.ForeignKeyConstraint(
            ["actor_user_id"],
            ["users.id"],
        ),
        sa.ForeignKeyConstraint(
            ["lot_id"],
            ["lots.id"],
        ),
        sa.PrimaryKeyConstraint("id"),
        sa.UniqueConstraint(
            "operation_id", "sequence", name="uq_stock_movements_operation_sequence"
        ),
    )
    op.create_index(op.f("ix_stock_movements_lot_id"), "stock_movements", ["lot_id"], unique=False)
    op.execute("""
        CREATE FUNCTION reject_stock_movement_changes() RETURNS trigger
        LANGUAGE plpgsql
        AS $$
        BEGIN
            RAISE EXCEPTION 'Stock movements are append-only' USING ERRCODE = '55000';
        END;
        $$
    """)
    op.execute("""
        CREATE TRIGGER stock_movements_append_only
        BEFORE UPDATE OR DELETE OR TRUNCATE ON stock_movements
        FOR EACH STATEMENT EXECUTE FUNCTION reject_stock_movement_changes()
    """)


def downgrade() -> None:
    op.drop_index(op.f("ix_stock_movements_lot_id"), table_name="stock_movements")
    op.drop_table("stock_movements")
    op.drop_table("lots")
    op.drop_table("store_inventory")
    op.drop_table("stock_receipts")
    op.drop_table("bins")
    op.execute("DROP FUNCTION reject_stock_movement_changes()")
