"""Add call-desk consent, phone orders, collection due and payment link delivery."""

from collections.abc import Sequence

import sqlalchemy as sa

from alembic import op

revision: str = "0014_assisted_orders"
down_revision: str | None = "0013_payment_capture"
branch_labels: str | Sequence[str] | None = None
depends_on: str | Sequence[str] | None = None
ORDER_STATES = (
    "PENDING_PAYMENT",
    "PAYMENT_EXPIRED",
    "CANCELLED",
    "CONFIRMED",
    "PICKING",
    "PACKED",
    "CANCEL_REQUESTED",
    "OUT_FOR_DELIVERY",
    "DELIVERED",
    "DELIVERY_FAILED",
    "RETURN_RECEIVED",
    "CLOSED_FAILED",
)


def upgrade() -> None:
    op.create_table(
        "assisted_order_sessions",
        sa.Column("id", sa.Uuid(), nullable=False),
        sa.Column("customer_id", sa.Uuid(), nullable=False),
        sa.Column("agent_id", sa.Uuid(), nullable=False),
        sa.Column("store_id", sa.Uuid(), nullable=False),
        sa.Column("cart_id", sa.Uuid(), nullable=True),
        sa.Column("quote_id", sa.Uuid(), nullable=True),
        sa.Column("order_id", sa.Uuid(), nullable=True),
        sa.Column("call_ref", sa.String(length=80), nullable=True),
        sa.Column("consented_at", sa.DateTime(timezone=True), nullable=True),
        sa.Column("confirmed_at", sa.DateTime(timezone=True), nullable=True),
        sa.Column("created_at", sa.DateTime(timezone=True), nullable=False),
        sa.Column("expires_at", sa.DateTime(timezone=True), nullable=False),
        sa.CheckConstraint(
            "(consented_at IS NULL) = (call_ref IS NULL)", name="ck_assisted_consent_context"
        ),
        sa.CheckConstraint(
            "(order_id IS NULL) = (confirmed_at IS NULL) AND"
            " (order_id IS NULL OR (consented_at IS NOT NULL AND quote_id IS NOT NULL))",
            name="ck_assisted_order_confirmation",
        ),
        sa.CheckConstraint("expires_at > created_at", name="ck_assisted_session_expiry"),
        sa.ForeignKeyConstraint(
            ["agent_id"],
            ["users.id"],
        ),
        sa.ForeignKeyConstraint(
            ["cart_id", "customer_id"],
            ["carts.id", "carts.customer_id"],
        ),
        sa.ForeignKeyConstraint(
            ["customer_id"],
            ["customer_profiles.user_id"],
        ),
        sa.ForeignKeyConstraint(
            ["order_id", "store_id"],
            ["orders.id", "orders.store_id"],
        ),
        sa.ForeignKeyConstraint(
            ["quote_id"],
            ["checkout_quotes.id"],
        ),
        sa.ForeignKeyConstraint(
            ["store_id"],
            ["stores.id"],
        ),
        sa.PrimaryKeyConstraint("id"),
        sa.UniqueConstraint("order_id"),
    )
    op.create_table(
        "order_door_collections",
        sa.Column("order_id", sa.Uuid(), nullable=False),
        sa.Column("authorized_by", sa.Uuid(), nullable=False),
        sa.Column("amount_paise", sa.BigInteger(), nullable=False),
        sa.Column("state", sa.String(length=20), server_default="COLLECTION_DUE", nullable=False),
        sa.Column("authorized_at", sa.DateTime(timezone=True), nullable=False),
        sa.Column("due_at", sa.DateTime(timezone=True), nullable=False),
        sa.CheckConstraint(
            "state IN ('COLLECTION_DUE','COLLECTION_FAILED','PAID','VOIDED')",
            name="ck_door_collection_state",
        ),
        sa.CheckConstraint("amount_paise > 0", name="ck_door_collection_amount"),
        sa.ForeignKeyConstraint(
            ["authorized_by"],
            ["users.id"],
        ),
        sa.ForeignKeyConstraint(
            ["order_id"],
            ["orders.id"],
        ),
        sa.PrimaryKeyConstraint("order_id"),
    )
    op.create_index(
        op.f("ix_order_door_collections_due_at"), "order_door_collections", ["due_at"], unique=False
    )
    op.create_table(
        "assisted_payment_messages",
        sa.Column("order_id", sa.Uuid(), nullable=False),
        sa.Column("session_id", sa.Uuid(), nullable=False),
        sa.Column("state", sa.String(length=12), server_default="QUEUED", nullable=False),
        sa.Column("claimed_at", sa.DateTime(timezone=True), nullable=True),
        sa.Column("attempt_id", sa.Uuid(), sa.ForeignKey("payment_attempts.id"), nullable=True),
        sa.Column("sent_at", sa.DateTime(timezone=True), nullable=True),
        sa.Column(
            "created_at",
            sa.DateTime(timezone=True),
            server_default=sa.text("now()"),
            nullable=False,
        ),
        sa.Column("expires_at", sa.DateTime(timezone=True), nullable=False),
        sa.CheckConstraint(
            "state IN ('QUEUED','SENT','EXPIRED','REVIEW')",
            name="ck_assisted_payment_message_state",
        ),
        sa.ForeignKeyConstraint(
            ["order_id"],
            ["orders.id"],
        ),
        sa.ForeignKeyConstraint(
            ["session_id"],
            ["assisted_order_sessions.id"],
        ),
        sa.PrimaryKeyConstraint("order_id"),
        sa.UniqueConstraint("session_id"),
    )
    op.add_column(
        "carts", sa.Column("channel", sa.String(length=8), server_default="APP", nullable=False)
    )
    op.drop_constraint("ck_cart_state", "carts", type_="check")
    op.create_check_constraint(
        "ck_cart_state",
        "carts",
        "revision > 0 AND status IN ('ACTIVE','CHECKED_OUT') AND channel IN ('APP','PHONE')",
    )
    op.drop_index("uq_active_customer_cart", table_name="carts")
    op.create_index(
        "uq_active_customer_cart",
        "carts",
        ["customer_id"],
        unique=True,
        postgresql_where=sa.text("status = 'ACTIVE' AND channel = 'APP'"),
    )
    _order_channel_check("channel IN ('APP','PHONE')")
    for table, columns in (
        (
            "assisted_order_sessions",
            "'cart_id','quote_id','order_id','call_ref','consented_at','confirmed_at'",
        ),
        ("order_door_collections", "'state'"),
        ("assisted_payment_messages", "'state','claimed_at','attempt_id','sent_at'"),
    ):
        op.execute(f"""
            CREATE TRIGGER assisted_snapshot_immutable BEFORE UPDATE OR DELETE ON {table}
            FOR EACH ROW EXECUTE FUNCTION protect_commerce_snapshot({columns})
        """)
        op.execute(f"""
            CREATE TRIGGER assisted_no_truncate BEFORE TRUNCATE ON {table}
            FOR EACH STATEMENT EXECUTE FUNCTION reject_stock_movement_changes()
        """)


def _order_channel_check(channel_expression: str) -> None:
    op.drop_constraint("ck_orders_state", "orders", type_="check")
    op.create_check_constraint(
        "ck_orders_state",
        "orders",
        f"status IN {ORDER_STATES} AND revision > 0 AND {channel_expression}",
    )


def downgrade() -> None:
    op.execute("""
        DO $$
        BEGIN
            IF EXISTS (SELECT 1 FROM assisted_order_sessions)
                OR EXISTS (SELECT 1 FROM orders WHERE channel = 'PHONE')
                OR EXISTS (SELECT 1 FROM carts WHERE channel = 'PHONE')
            THEN
                RAISE EXCEPTION 'Assisted checkout downgrade would remove phone order history';
            END IF;
        END;
        $$;
    """)
    _order_channel_check("channel = 'APP'")
    op.drop_index("uq_active_customer_cart", table_name="carts")
    op.create_index(
        "uq_active_customer_cart",
        "carts",
        ["customer_id"],
        unique=True,
        postgresql_where=sa.text("status = 'ACTIVE'"),
    )
    op.drop_constraint("ck_cart_state", "carts", type_="check")
    op.create_check_constraint(
        "ck_cart_state", "carts", "revision > 0 AND status IN ('ACTIVE','CHECKED_OUT')"
    )
    op.drop_column("carts", "channel")
    op.drop_table("assisted_payment_messages")
    op.drop_index(op.f("ix_order_door_collections_due_at"), table_name="order_door_collections")
    op.drop_table("order_door_collections")
    op.drop_table("assisted_order_sessions")
