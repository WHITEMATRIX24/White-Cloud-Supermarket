"""Add protected commerce snapshots and order-linked stock and capacity reservations."""

from collections.abc import Sequence

import sqlalchemy as sa
from sqlalchemy.dialects import postgresql

from alembic import op

revision: str = "0012_commerce_foundation"
down_revision: str | None = "0011_delivery_foundation"
branch_labels: str | Sequence[str] | None = None
depends_on: str | Sequence[str] | None = None

ORDER_STATE_SQL = (
    "('PENDING_PAYMENT', 'PAYMENT_EXPIRED', 'CANCELLED', 'CONFIRMED', 'PICKING', 'PACKED',"
    " 'CANCEL_REQUESTED', 'OUT_FOR_DELIVERY', 'DELIVERED', 'DELIVERY_FAILED',"
    " 'RETURN_RECEIVED', 'CLOSED_FAILED')"
)
AMOUNT_CHECK = (
    "merchandise_paise >= 0 AND delivery_fee_paise >= 0 AND tax_added_paise >= 0"
    " AND tax_paise >= tax_added_paise"
    " AND payable_paise = merchandise_paise + delivery_fee_paise + tax_added_paise"
)


def upgrade() -> None:
    op.create_unique_constraint("uq_capacity_window_store", "capacity_windows", ["id", "store_id"])
    op.create_unique_constraint(
        "uq_customer_address_owner", "customer_addresses", ["id", "customer_id"]
    )
    op.create_unique_constraint(
        "uq_lot_allocation_scope", "lots", ["id", "store_id", "sku_id", "product_version_id"]
    )
    op.create_table(
        "product_tax_profiles",
        sa.Column("id", sa.Uuid(), nullable=False),
        sa.Column("classification_id", sa.Uuid(), nullable=False),
        sa.Column("hsn", sa.String(length=8), nullable=False),
        sa.Column("cgst_bps", sa.Integer(), nullable=False),
        sa.Column("sgst_bps", sa.Integer(), nullable=False),
        sa.Column("igst_bps", sa.Integer(), nullable=False),
        sa.Column("tax_inclusive", sa.Boolean(), nullable=False),
        sa.Column("starts_at", sa.DateTime(timezone=True), nullable=False),
        sa.Column("ends_at", sa.DateTime(timezone=True), nullable=False),
        sa.Column("revision", sa.Integer(), nullable=False),
        sa.Column("reviewed_by", sa.Uuid(), nullable=False),
        sa.Column("review_reference", sa.String(length=120), nullable=False),
        sa.Column(
            "created_at",
            sa.DateTime(timezone=True),
            server_default=sa.text("now()"),
            nullable=False,
        ),
        postgresql.ExcludeConstraint(
            (sa.column("classification_id"), "="),
            (sa.text("tstzrange(starts_at, ends_at, '[)')"), "&&"),
            using="gist",
            name="ex_product_tax_period",
            ops={"classification_id": "public.gist_uuid_ops"},
        ),
        sa.CheckConstraint(
            "hsn ~ '^[0-9]{4,8}$' AND cgst_bps BETWEEN 0 AND 10000"
            " AND sgst_bps BETWEEN 0 AND 10000 AND cgst_bps + sgst_bps <= 10000"
            " AND igst_bps BETWEEN 0 AND 10000 AND starts_at < ends_at AND revision > 0",
            name="ck_product_tax_profile",
        ),
        sa.ForeignKeyConstraint(
            ["classification_id"],
            ["tax_classifications.id"],
        ),
        sa.ForeignKeyConstraint(
            ["reviewed_by"],
            ["users.id"],
        ),
        sa.PrimaryKeyConstraint("id"),
        sa.UniqueConstraint("classification_id", "revision", name="uq_product_tax_revision"),
    )
    op.create_table(
        "store_tax_contexts",
        sa.Column("id", sa.Uuid(), nullable=False),
        sa.Column("store_id", sa.Uuid(), nullable=False),
        sa.Column("origin_state", sa.String(length=100), nullable=False),
        sa.Column(
            "approved_postal_states", postgresql.JSONB(astext_type=sa.Text()), nullable=False
        ),
        sa.Column("seller_registration_ref", sa.String(length=120), nullable=False),
        sa.Column("delivery_central_share_bps", sa.Integer(), nullable=False),
        sa.Column("starts_at", sa.DateTime(timezone=True), nullable=False),
        sa.Column("ends_at", sa.DateTime(timezone=True), nullable=False),
        sa.Column("revision", sa.Integer(), nullable=False),
        sa.Column("reviewed_by", sa.Uuid(), nullable=False),
        sa.Column("review_reference", sa.String(length=120), nullable=False),
        sa.Column(
            "created_at",
            sa.DateTime(timezone=True),
            server_default=sa.text("now()"),
            nullable=False,
        ),
        postgresql.ExcludeConstraint(
            (sa.column("store_id"), "="),
            (sa.text("tstzrange(starts_at, ends_at, '[)')"), "&&"),
            using="gist",
            name="ex_store_tax_period",
            ops={"store_id": "public.gist_uuid_ops"},
        ),
        sa.CheckConstraint(
            "starts_at < ends_at AND revision > 0"
            " AND delivery_central_share_bps BETWEEN 0 AND 10000"
            " AND jsonb_typeof(approved_postal_states) = 'object'"
            " AND approved_postal_states <> '{}'::jsonb",
            name="ck_store_tax_context",
        ),
        sa.ForeignKeyConstraint(
            ["reviewed_by"],
            ["users.id"],
        ),
        sa.ForeignKeyConstraint(
            ["store_id"],
            ["stores.id"],
        ),
        sa.PrimaryKeyConstraint("id"),
        sa.UniqueConstraint("store_id", "revision", name="uq_store_tax_revision"),
    )
    op.create_table(
        "carts",
        sa.Column("id", sa.Uuid(), nullable=False),
        sa.Column("customer_id", sa.Uuid(), nullable=False),
        sa.Column("store_id", sa.Uuid(), nullable=False),
        sa.Column("address_id", sa.Uuid(), nullable=False),
        sa.Column("status", sa.String(length=16), server_default="ACTIVE", nullable=False),
        sa.Column("revision", sa.Integer(), server_default="1", nullable=False),
        sa.Column(
            "created_at",
            sa.DateTime(timezone=True),
            server_default=sa.text("now()"),
            nullable=False,
        ),
        sa.Column(
            "updated_at",
            sa.DateTime(timezone=True),
            server_default=sa.text("now()"),
            nullable=False,
        ),
        sa.CheckConstraint(
            "revision > 0 AND status IN ('ACTIVE','CHECKED_OUT')", name="ck_cart_state"
        ),
        sa.ForeignKeyConstraint(
            ["address_id", "customer_id"],
            ["customer_addresses.id", "customer_addresses.customer_id"],
        ),
        sa.ForeignKeyConstraint(
            ["customer_id"],
            ["customer_profiles.user_id"],
        ),
        sa.ForeignKeyConstraint(
            ["store_id"],
            ["stores.id"],
        ),
        sa.PrimaryKeyConstraint("id"),
        sa.UniqueConstraint("id", "customer_id", name="uq_cart_owner"),
    )
    op.create_index(
        "uq_active_customer_cart",
        "carts",
        ["customer_id"],
        unique=True,
        postgresql_where=sa.text("status = 'ACTIVE'"),
    )
    op.create_table(
        "cart_items",
        sa.Column("cart_id", sa.Uuid(), nullable=False),
        sa.Column("sku_id", sa.Uuid(), nullable=False),
        sa.Column("quantity", sa.Integer(), nullable=False),
        sa.Column("advisory_price_paise", sa.BigInteger(), nullable=False),
        sa.CheckConstraint(
            "quantity BETWEEN 1 AND 99 AND advisory_price_paise >= 0", name="ck_cart_items_quantity"
        ),
        sa.ForeignKeyConstraint(
            ["cart_id"],
            ["carts.id"],
        ),
        sa.ForeignKeyConstraint(
            ["sku_id"],
            ["skus.id"],
        ),
        sa.PrimaryKeyConstraint("cart_id", "sku_id"),
    )
    op.create_table(
        "checkout_quotes",
        sa.Column("id", sa.Uuid(), nullable=False),
        sa.Column("customer_id", sa.Uuid(), nullable=False),
        sa.Column("cart_id", sa.Uuid(), nullable=False),
        sa.Column("cart_revision", sa.Integer(), nullable=False),
        sa.Column("address_id", sa.Uuid(), nullable=False),
        sa.Column("address_revision", sa.Integer(), nullable=False),
        sa.Column("store_id", sa.Uuid(), nullable=False),
        sa.Column("service_area_id", sa.Uuid(), nullable=False),
        sa.Column("capacity_policy_id", sa.Uuid(), nullable=False),
        sa.Column("window_start", sa.DateTime(timezone=True), nullable=False),
        sa.Column("window_end", sa.DateTime(timezone=True), nullable=False),
        sa.Column("snapshot", postgresql.JSONB(astext_type=sa.Text()), nullable=False),
        sa.Column("created_at", sa.DateTime(timezone=True), nullable=False),
        sa.Column("expires_at", sa.DateTime(timezone=True), nullable=False),
        sa.Column("merchandise_paise", sa.BigInteger(), nullable=False),
        sa.Column("delivery_fee_paise", sa.BigInteger(), nullable=False),
        sa.Column("tax_paise", sa.BigInteger(), nullable=False),
        sa.Column("tax_added_paise", sa.BigInteger(), nullable=False),
        sa.Column("payable_paise", sa.BigInteger(), nullable=False),
        sa.CheckConstraint(
            "cart_revision > 0 AND address_revision > 0 AND created_at < expires_at"
            " AND window_start < window_end",
            name="ck_checkout_quote_bounds",
        ),
        sa.CheckConstraint(
            AMOUNT_CHECK,
            name="ck_checkout_quote_amounts",
        ),
        sa.ForeignKeyConstraint(
            ["address_id", "customer_id"],
            ["customer_addresses.id", "customer_addresses.customer_id"],
        ),
        sa.ForeignKeyConstraint(
            ["capacity_policy_id"],
            ["capacity_policies.id"],
        ),
        sa.ForeignKeyConstraint(
            ["cart_id", "customer_id"],
            ["carts.id", "carts.customer_id"],
        ),
        sa.ForeignKeyConstraint(
            ["store_id", "service_area_id"],
            ["store_service_areas.store_id", "store_service_areas.service_area_id"],
        ),
        sa.PrimaryKeyConstraint("id"),
        sa.UniqueConstraint(
            "id", "customer_id", "store_id", "service_area_id", name="uq_quote_scope"
        ),
    )
    op.create_index(
        "ix_checkout_quotes_owner", "checkout_quotes", ["customer_id", "id"], unique=False
    )
    op.create_table(
        "orders",
        sa.Column("id", sa.Uuid(), nullable=False),
        sa.Column("public_ref", sa.String(length=36), nullable=False),
        sa.Column("customer_id", sa.Uuid(), nullable=False),
        sa.Column("store_id", sa.Uuid(), nullable=False),
        sa.Column("service_area_id", sa.Uuid(), nullable=False),
        sa.Column("quote_id", sa.Uuid(), nullable=False),
        sa.Column("channel", sa.String(length=8), server_default="APP", nullable=False),
        sa.Column("status", sa.String(length=24), server_default="PENDING_PAYMENT", nullable=False),
        sa.Column("revision", sa.Integer(), server_default="1", nullable=False),
        sa.Column("safety_blocked", sa.Boolean(), server_default=sa.text("false"), nullable=False),
        sa.Column("address_snapshot", postgresql.JSONB(astext_type=sa.Text()), nullable=False),
        sa.Column("delivery_tax_snapshot", postgresql.JSONB(astext_type=sa.Text()), nullable=False),
        sa.Column("window_start", sa.DateTime(timezone=True), nullable=False),
        sa.Column("window_end", sa.DateTime(timezone=True), nullable=False),
        sa.Column("reservation_deadline", sa.DateTime(timezone=True), nullable=False),
        sa.Column("late_payment_until", sa.DateTime(timezone=True), nullable=False),
        sa.Column("confirmed_at", sa.DateTime(timezone=True), nullable=True),
        sa.Column("created_at", sa.DateTime(timezone=True), nullable=False),
        sa.Column("updated_at", sa.DateTime(timezone=True), nullable=False),
        sa.Column("merchandise_paise", sa.BigInteger(), nullable=False),
        sa.Column("delivery_fee_paise", sa.BigInteger(), nullable=False),
        sa.Column("tax_paise", sa.BigInteger(), nullable=False),
        sa.Column("tax_added_paise", sa.BigInteger(), nullable=False),
        sa.Column("payable_paise", sa.BigInteger(), nullable=False),
        sa.CheckConstraint(
            f"status IN {ORDER_STATE_SQL} AND revision > 0 AND channel = 'APP'",
            name="ck_orders_state",
        ),
        sa.CheckConstraint(
            "created_at < reservation_deadline AND window_start < window_end",
            name="ck_orders_bounds",
        ),
        sa.CheckConstraint(
            AMOUNT_CHECK,
            name="ck_orders_amounts",
        ),
        sa.ForeignKeyConstraint(
            ["quote_id", "customer_id", "store_id", "service_area_id"],
            [
                "checkout_quotes.id",
                "checkout_quotes.customer_id",
                "checkout_quotes.store_id",
                "checkout_quotes.service_area_id",
            ],
        ),
        sa.PrimaryKeyConstraint("id"),
        sa.UniqueConstraint("id", "store_id", name="uq_order_store"),
        sa.UniqueConstraint("public_ref"),
        sa.UniqueConstraint("quote_id", name="uq_order_accepted_quote"),
    )
    op.create_index("ix_orders_customer_id", "orders", ["customer_id", "id"], unique=False)
    op.create_index(
        "ix_orders_pending_deadline",
        "orders",
        ["reservation_deadline", "id"],
        unique=False,
        postgresql_where=sa.text("status = 'PENDING_PAYMENT'"),
    )
    op.create_index("ix_orders_store_id", "orders", ["store_id", "id"], unique=False)
    op.create_table(
        "capacity_allocations",
        sa.Column("id", sa.Uuid(), nullable=False),
        sa.Column("order_id", sa.Uuid(), nullable=False),
        sa.Column("store_id", sa.Uuid(), nullable=False),
        sa.Column("window_id", sa.Uuid(), nullable=False),
        sa.Column("orders", sa.Integer(), nullable=False),
        sa.Column("item_units", sa.Integer(), nullable=False),
        sa.Column("state", sa.String(length=12), server_default="HELD", nullable=False),
        sa.Column(
            "created_at",
            sa.DateTime(timezone=True),
            server_default=sa.text("now()"),
            nullable=False,
        ),
        sa.Column("released_at", sa.DateTime(timezone=True), nullable=True),
        sa.CheckConstraint(
            "orders > 0 AND item_units > 0 AND"
            " ((state IN ('HELD','COMMITTED','CONSUMED') AND released_at IS NULL) OR"
            " (state = 'RELEASED' AND released_at IS NOT NULL))",
            name="ck_capacity_allocation_state",
        ),
        sa.ForeignKeyConstraint(
            ["order_id", "store_id"],
            ["orders.id", "orders.store_id"],
        ),
        sa.ForeignKeyConstraint(
            ["window_id", "store_id"],
            ["capacity_windows.id", "capacity_windows.store_id"],
        ),
        sa.PrimaryKeyConstraint("id"),
    )
    op.create_index(
        "ix_capacity_allocation_window", "capacity_allocations", ["window_id"], unique=False
    )
    op.create_index(
        "uq_capacity_allocation_live_order",
        "capacity_allocations",
        ["order_id"],
        unique=True,
        postgresql_where=sa.text("state <> 'RELEASED'"),
    )
    op.create_table(
        "order_exceptions",
        sa.Column("id", sa.Uuid(), nullable=False),
        sa.Column("order_id", sa.Uuid(), nullable=False),
        sa.Column("store_id", sa.Uuid(), nullable=False),
        sa.Column("code", sa.String(length=48), nullable=False),
        sa.Column("short_units", sa.Integer(), nullable=True),
        sa.Column("resource_id", sa.Uuid(), nullable=False),
        sa.Column("request_id", sa.Uuid(), nullable=False),
        sa.Column(
            "created_at",
            sa.DateTime(timezone=True),
            server_default=sa.text("now()"),
            nullable=False,
        ),
        sa.ForeignKeyConstraint(
            ["order_id", "store_id"],
            ["orders.id", "orders.store_id"],
        ),
        sa.PrimaryKeyConstraint("id"),
        sa.UniqueConstraint("order_id", "code", "resource_id", name="uq_order_exception_scope"),
        sa.CheckConstraint("short_units > 0", name="ck_order_exception_short_units"),
    )
    op.create_index(
        "ix_order_exceptions_store", "order_exceptions", ["store_id", "id"], unique=False
    )
    op.create_table(
        "order_state_history",
        sa.Column("id", sa.Uuid(), nullable=False),
        sa.Column("order_id", sa.Uuid(), nullable=False),
        sa.Column("revision", sa.Integer(), nullable=False),
        sa.Column("from_status", sa.String(length=24), nullable=True),
        sa.Column("to_status", sa.String(length=24), nullable=False),
        sa.Column("reason", sa.String(length=80), nullable=False),
        sa.Column("actor_id", sa.Uuid(), nullable=True),
        sa.Column("request_id", sa.Uuid(), nullable=False),
        sa.Column(
            "created_at",
            sa.DateTime(timezone=True),
            server_default=sa.text("now()"),
            nullable=False,
        ),
        sa.CheckConstraint(
            f"to_status IN {ORDER_STATE_SQL} AND revision > 0",
            name="ck_order_history_state",
        ),
        sa.ForeignKeyConstraint(
            ["actor_id"],
            ["users.id"],
        ),
        sa.ForeignKeyConstraint(
            ["order_id"],
            ["orders.id"],
        ),
        sa.PrimaryKeyConstraint("id"),
        sa.UniqueConstraint("order_id", "revision", name="uq_order_history_revision"),
    )
    op.create_table(
        "reservations",
        sa.Column("id", sa.Uuid(), nullable=False),
        sa.Column("order_id", sa.Uuid(), nullable=False),
        sa.Column("store_id", sa.Uuid(), nullable=False),
        sa.Column("generation", sa.Integer(), server_default="1", nullable=False),
        sa.Column("state", sa.String(length=12), server_default="ACTIVE", nullable=False),
        sa.Column("created_at", sa.DateTime(timezone=True), nullable=False),
        sa.Column("expires_at", sa.DateTime(timezone=True), nullable=False),
        sa.Column("closed_at", sa.DateTime(timezone=True), nullable=True),
        sa.CheckConstraint(
            "generation > 0 AND expires_at > created_at AND"
            " ((state IN ('ACTIVE','FIRM') AND closed_at IS NULL) OR"
            " (state IN ('RELEASED','EXPIRED','CLOSED') AND closed_at IS NOT NULL))",
            name="ck_reservation_state",
        ),
        sa.ForeignKeyConstraint(
            ["order_id", "store_id"],
            ["orders.id", "orders.store_id"],
        ),
        sa.PrimaryKeyConstraint("id"),
        sa.UniqueConstraint("id", "order_id", "store_id", name="uq_reservation_scope"),
        sa.UniqueConstraint("order_id", "generation", name="uq_reservation_generation"),
    )
    op.create_index(
        "uq_live_reservation_order",
        "reservations",
        ["order_id"],
        unique=True,
        postgresql_where=sa.text("state IN ('ACTIVE','FIRM')"),
    )
    op.create_table(
        "order_items",
        sa.Column("id", sa.Uuid(), nullable=False),
        sa.Column("order_id", sa.Uuid(), nullable=False),
        sa.Column("store_id", sa.Uuid(), nullable=False),
        sa.Column("sku_id", sa.Uuid(), nullable=False),
        sa.Column("product_version_id", sa.Uuid(), nullable=False),
        sa.Column("label_version_id", sa.Uuid(), nullable=False),
        sa.Column("price_version_id", sa.Uuid(), nullable=False),
        sa.Column("name", sa.String(length=200), nullable=False),
        sa.Column("quantity", sa.Integer(), nullable=False),
        sa.Column("cancelled_quantity", sa.Integer(), server_default="0", nullable=False),
        sa.Column("fulfilled_quantity", sa.Integer(), server_default="0", nullable=False),
        sa.Column("unit_price_paise", sa.BigInteger(), nullable=False),
        sa.Column("mrp_paise", sa.BigInteger(), nullable=False),
        sa.Column("gross_paise", sa.BigInteger(), nullable=False),
        sa.Column("tax_snapshot", postgresql.JSONB(astext_type=sa.Text()), nullable=False),
        sa.CheckConstraint(
            "quantity > 0 AND cancelled_quantity >= 0 AND fulfilled_quantity >= 0"
            " AND cancelled_quantity + fulfilled_quantity <= quantity",
            name="ck_order_item_quantity",
        ),
        sa.CheckConstraint(
            "unit_price_paise >= 0 AND unit_price_paise <= mrp_paise AND gross_paise >= 0",
            name="ck_order_item_amounts",
        ),
        sa.ForeignKeyConstraint(
            ["label_version_id", "sku_id"],
            ["product_label_versions.id", "product_label_versions.sku_id"],
        ),
        sa.ForeignKeyConstraint(
            ["order_id", "store_id"],
            ["orders.id", "orders.store_id"],
        ),
        sa.ForeignKeyConstraint(
            ["price_version_id"],
            ["store_price_versions.id"],
        ),
        sa.ForeignKeyConstraint(
            ["product_version_id", "sku_id"],
            ["product_versions.id", "product_versions.sku_id"],
        ),
        sa.PrimaryKeyConstraint("id"),
        sa.UniqueConstraint(
            "id", "order_id", "store_id", "sku_id", "product_version_id", name="uq_order_item_scope"
        ),
        sa.UniqueConstraint("order_id", "sku_id", name="uq_order_item_sku"),
    )
    op.create_table(
        "reservation_lines",
        sa.Column("id", sa.Uuid(), nullable=False),
        sa.Column("reservation_id", sa.Uuid(), nullable=False),
        sa.Column("order_item_id", sa.Uuid(), nullable=False),
        sa.Column("order_id", sa.Uuid(), nullable=False),
        sa.Column("store_id", sa.Uuid(), nullable=False),
        sa.Column("sku_id", sa.Uuid(), nullable=False),
        sa.Column("product_version_id", sa.Uuid(), nullable=False),
        sa.Column("quantity", sa.Integer(), nullable=False),
        sa.CheckConstraint("quantity > 0", name="ck_reservation_line_units"),
        sa.ForeignKeyConstraint(
            ["order_item_id", "order_id", "store_id", "sku_id", "product_version_id"],
            [
                "order_items.id",
                "order_items.order_id",
                "order_items.store_id",
                "order_items.sku_id",
                "order_items.product_version_id",
            ],
        ),
        sa.ForeignKeyConstraint(
            ["reservation_id", "order_id", "store_id"],
            ["reservations.id", "reservations.order_id", "reservations.store_id"],
        ),
        sa.PrimaryKeyConstraint("id"),
        sa.UniqueConstraint(
            "id", "store_id", "sku_id", "product_version_id", name="uq_reservation_line_scope"
        ),
        sa.UniqueConstraint("reservation_id", "order_item_id", name="uq_reservation_line_item"),
    )
    op.create_table(
        "reservation_allocations",
        sa.Column("id", sa.Uuid(), nullable=False),
        sa.Column("line_id", sa.Uuid(), nullable=False),
        sa.Column("store_id", sa.Uuid(), nullable=False),
        sa.Column("sku_id", sa.Uuid(), nullable=False),
        sa.Column("product_version_id", sa.Uuid(), nullable=False),
        sa.Column("lot_id", sa.Uuid(), nullable=False),
        sa.Column("bin_id", sa.Uuid(), nullable=False),
        sa.Column("allocated", sa.Integer(), nullable=False),
        sa.Column("released", sa.Integer(), server_default="0", nullable=False),
        sa.Column("picked", sa.Integer(), server_default="0", nullable=False),
        sa.Column("movement_id", sa.Uuid(), nullable=False),
        sa.Column(
            "created_at",
            sa.DateTime(timezone=True),
            server_default=sa.text("now()"),
            nullable=False,
        ),
        sa.CheckConstraint(
            "allocated > 0 AND released >= 0 AND picked >= 0 AND released + picked <= allocated",
            name="ck_reservation_allocation_units",
        ),
        sa.ForeignKeyConstraint(
            ["line_id", "store_id", "sku_id", "product_version_id"],
            [
                "reservation_lines.id",
                "reservation_lines.store_id",
                "reservation_lines.sku_id",
                "reservation_lines.product_version_id",
            ],
        ),
        sa.ForeignKeyConstraint(
            ["lot_id", "bin_id", "store_id"],
            ["lot_bin_balances.lot_id", "lot_bin_balances.bin_id", "lot_bin_balances.store_id"],
        ),
        sa.ForeignKeyConstraint(
            ["lot_id", "store_id", "sku_id", "product_version_id"],
            ["lots.id", "lots.store_id", "lots.sku_id", "lots.product_version_id"],
        ),
        sa.ForeignKeyConstraint(
            ["movement_id"],
            ["stock_movements.id"],
        ),
        sa.PrimaryKeyConstraint("id"),
    )
    op.create_index(
        "ix_reservation_allocation_line", "reservation_allocations", ["line_id"], unique=False
    )
    op.create_index(
        "ix_reserved_lot_bin",
        "reservation_allocations",
        ["lot_id", "bin_id"],
        unique=False,
        postgresql_where=sa.text("allocated > released + picked"),
    )
    for table in (
        "checkout_quotes",
        "order_state_history",
        "order_exceptions",
        "reservation_lines",
        "product_tax_profiles",
        "store_tax_contexts",
    ):
        op.execute(f"""
            CREATE TRIGGER commerce_append_only BEFORE UPDATE OR DELETE OR TRUNCATE ON {table}
            FOR EACH STATEMENT EXECUTE FUNCTION reject_stock_movement_changes()
        """)
    op.execute("""
        CREATE FUNCTION protect_commerce_snapshot() RETURNS trigger LANGUAGE plpgsql AS $$
        BEGIN
            IF TG_OP <> 'UPDATE'
                OR (to_jsonb(NEW) - TG_ARGV) IS DISTINCT FROM (to_jsonb(OLD) - TG_ARGV)
            THEN
                RAISE EXCEPTION 'Commerce snapshots are immutable' USING ERRCODE = '55000';
            END IF;
            IF (TG_TABLE_NAME = 'reservations' AND to_jsonb(OLD)->>'state'
                  IN ('RELEASED', 'EXPIRED', 'CLOSED'))
               OR (TG_TABLE_NAME = 'capacity_allocations' AND to_jsonb(OLD)->>'state'
                  IN ('RELEASED', 'CONSUMED'))
               OR (TG_TABLE_NAME = 'orders' AND to_jsonb(OLD)->>'status'
                  IN ('CANCELLED','DELIVERED','CLOSED_FAILED')
                  AND to_jsonb(NEW)->>'status' <> to_jsonb(OLD)->>'status')
            THEN
                RAISE EXCEPTION 'Terminal commerce state is immutable' USING ERRCODE = '55000';
            END IF;
            IF TG_TABLE_NAME = 'reservation_allocations' AND (
                (to_jsonb(NEW)->>'released')::integer < (to_jsonb(OLD)->>'released')::integer
                OR (to_jsonb(NEW)->>'picked')::integer < (to_jsonb(OLD)->>'picked')::integer
                OR EXISTS (
                    SELECT 1 FROM reservations r JOIN reservation_lines l ON l.reservation_id = r.id
                    WHERE l.id = (to_jsonb(OLD)->>'line_id')::uuid
                    AND r.state NOT IN ('ACTIVE', 'FIRM')
                )
            ) THEN
                RAISE EXCEPTION 'Stock allocation history is immutable' USING ERRCODE = '55000';
            END IF;
            RETURN NEW;
        END;
        $$;
    """)
    for table, arguments in (
        ("orders", "'status','revision','safety_blocked','updated_at','confirmed_at'"),
        ("order_items", "'cancelled_quantity','fulfilled_quantity'"),
        ("reservations", "'state','closed_at'"),
        ("reservation_allocations", "'released','picked'"),
        ("capacity_allocations", "'state','released_at'"),
    ):
        op.execute(f"""
            CREATE TRIGGER commerce_snapshot_immutable BEFORE UPDATE OR DELETE ON {table}
            FOR EACH ROW EXECUTE FUNCTION protect_commerce_snapshot({arguments})
        """)
        op.execute(f"""
            CREATE TRIGGER commerce_no_truncate BEFORE TRUNCATE ON {table}
            FOR EACH STATEMENT EXECUTE FUNCTION reject_stock_movement_changes()
        """)


def downgrade() -> None:
    op.execute("""
        DO $$
        BEGIN
            IF EXISTS (SELECT 1 FROM orders) THEN
                RAISE EXCEPTION 'Commerce downgrade would remove order and reservation history';
            END IF;
        END;
        $$;
    """)
    op.drop_index(
        "ix_reserved_lot_bin",
        table_name="reservation_allocations",
        postgresql_where=sa.text("allocated > released + picked"),
    )
    op.drop_index("ix_reservation_allocation_line", table_name="reservation_allocations")
    op.drop_table("reservation_allocations")
    op.drop_table("reservation_lines")
    op.drop_table("order_items")
    op.drop_index(
        "uq_live_reservation_order",
        table_name="reservations",
        postgresql_where=sa.text("state IN ('ACTIVE','FIRM')"),
    )
    op.drop_table("reservations")
    op.drop_table("order_state_history")
    op.drop_index("ix_order_exceptions_store", table_name="order_exceptions")
    op.drop_table("order_exceptions")
    op.drop_index(
        "uq_capacity_allocation_live_order",
        table_name="capacity_allocations",
        postgresql_where=sa.text("state <> 'RELEASED'"),
    )
    op.drop_index("ix_capacity_allocation_window", table_name="capacity_allocations")
    op.drop_table("capacity_allocations")
    op.drop_index("ix_orders_store_id", table_name="orders")
    op.drop_index(
        "ix_orders_pending_deadline",
        table_name="orders",
        postgresql_where=sa.text("status = 'PENDING_PAYMENT'"),
    )
    op.drop_index("ix_orders_customer_id", table_name="orders")
    op.drop_table("orders")
    op.drop_index("ix_checkout_quotes_owner", table_name="checkout_quotes")
    op.drop_table("checkout_quotes")
    op.drop_table("cart_items")
    op.drop_index(
        "uq_active_customer_cart", table_name="carts", postgresql_where=sa.text("status = 'ACTIVE'")
    )
    op.drop_table("carts")
    op.drop_table("store_tax_contexts")
    op.drop_table("product_tax_profiles")
    op.drop_constraint("uq_lot_allocation_scope", "lots", type_="unique")
    op.drop_constraint("uq_customer_address_owner", "customer_addresses", type_="unique")
    op.drop_constraint("uq_capacity_window_store", "capacity_windows", type_="unique")
    op.execute("DROP FUNCTION protect_commerce_snapshot()")
