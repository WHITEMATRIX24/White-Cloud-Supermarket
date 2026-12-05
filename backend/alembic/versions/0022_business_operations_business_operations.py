"""Add cess configuration, support, fiscal documents and separately approved media."""

from collections.abc import Sequence

import sqlalchemy as sa
from sqlalchemy.dialects import postgresql

from alembic import op

revision: str = "0022_business_operations"
down_revision: str | None = "0021_notification_outbox"
branch_labels: str | Sequence[str] | None = None
depends_on: str | Sequence[str] | None = None


def upgrade() -> None:
    op.create_table(
        "invoice_document_sequences",
        sa.Column("entity_id", sa.Uuid(), nullable=False),
        sa.Column("series", sa.String(length=12), nullable=False),
        sa.Column("fiscal_year", sa.Integer(), nullable=False),
        sa.Column("last_number", sa.Integer(), nullable=False),
        sa.CheckConstraint("last_number > 0", name="ck_invoice_last_number"),
        sa.ForeignKeyConstraint(
            ["entity_id"],
            ["legal_entities.id"],
        ),
        sa.PrimaryKeyConstraint("entity_id", "series", "fiscal_year"),
    )
    op.create_table(
        "invoice_document_policies",
        sa.Column("id", sa.Uuid(), nullable=False),
        sa.Column("store_id", sa.Uuid(), nullable=False),
        sa.Column("revision", sa.Integer(), nullable=False),
        sa.Column("registration_ref", sa.String(length=120), nullable=False),
        sa.Column("gstin", sa.String(length=15), nullable=False),
        sa.Column("billing_address", sa.String(length=500), nullable=False),
        sa.Column("invoice_series", sa.String(length=12), nullable=False),
        sa.Column("credit_series", sa.String(length=12), nullable=False),
        sa.Column("fiscal_start_month", sa.Integer(), nullable=False),
        sa.Column("approved_by", sa.Uuid(), nullable=False),
        sa.Column("review_ref", sa.String(length=120), nullable=False),
        sa.Column(
            "created_at",
            sa.DateTime(timezone=True),
            server_default=sa.text("now()"),
            nullable=False,
        ),
        sa.CheckConstraint(
            "revision > 0 AND fiscal_start_month BETWEEN 1 AND 12"
            " AND invoice_series <> credit_series",
            name="ck_invoice_document_policy",
        ),
        sa.ForeignKeyConstraint(
            ["approved_by"],
            ["users.id"],
        ),
        sa.ForeignKeyConstraint(
            ["store_id"],
            ["stores.id"],
        ),
        sa.PrimaryKeyConstraint("id"),
        sa.UniqueConstraint("store_id", "revision", name="uq_invoice_document_policy_revision"),
    )
    op.create_table(
        "product_media",
        sa.Column("id", sa.Uuid(), nullable=False),
        sa.Column("store_id", sa.Uuid(), nullable=False),
        sa.Column("version_id", sa.Uuid(), nullable=False),
        sa.Column("object_key", sa.String(length=256), nullable=False),
        sa.Column("checksum", sa.String(length=64), nullable=False),
        sa.Column("display_order", sa.Integer(), nullable=False),
        sa.Column("alt_text", sa.String(length=160), nullable=False),
        sa.Column("width", sa.Integer(), nullable=False),
        sa.Column("height", sa.Integer(), nullable=False),
        sa.Column("size_bytes", sa.Integer(), nullable=False),
        sa.Column("content_type", sa.String(length=32), nullable=False),
        sa.Column("state", sa.String(length=12), server_default="UPLOADED", nullable=False),
        sa.Column("uploaded_by", sa.Uuid(), nullable=False),
        sa.Column("approved_by", sa.Uuid(), nullable=True),
        sa.Column(
            "created_at",
            sa.DateTime(timezone=True),
            server_default=sa.text("now()"),
            nullable=False,
        ),
        sa.CheckConstraint(
            "size_bytes > 0 AND display_order >= 0 AND width > 0 AND height > 0"
            " AND state IN ('UPLOADED','APPROVED','PUBLISHED','ARCHIVED')",
            name="ck_product_media_state",
        ),
        sa.ForeignKeyConstraint(
            ["approved_by"],
            ["users.id"],
        ),
        sa.ForeignKeyConstraint(
            ["store_id"],
            ["stores.id"],
        ),
        sa.ForeignKeyConstraint(
            ["uploaded_by"],
            ["users.id"],
        ),
        sa.ForeignKeyConstraint(
            ["version_id"],
            ["product_versions.id"],
        ),
        sa.PrimaryKeyConstraint("id"),
        sa.UniqueConstraint("object_key"),
    )
    op.create_index(
        "ix_product_media_listing",
        "product_media",
        ["store_id", "version_id", "state", "display_order"],
        unique=False,
    )
    op.create_table(
        "invoices",
        sa.Column("id", sa.Uuid(), nullable=False),
        sa.Column("order_id", sa.Uuid(), nullable=False),
        sa.Column("store_id", sa.Uuid(), nullable=False),
        sa.Column("entity_id", sa.Uuid(), nullable=False),
        sa.Column("policy_id", sa.Uuid(), nullable=False),
        sa.Column("number", sa.String(length=32), nullable=False),
        sa.Column("issued_at", sa.DateTime(timezone=True), nullable=False),
        sa.Column("issued_by", sa.Uuid(), nullable=False),
        sa.Column("total_paise", sa.BigInteger(), nullable=False),
        sa.Column("seller_snapshot", postgresql.JSONB(astext_type=sa.Text()), nullable=False),
        sa.Column("address_snapshot", postgresql.JSONB(astext_type=sa.Text()), nullable=False),
        sa.Column("supply_snapshot", postgresql.JSONB(astext_type=sa.Text()), nullable=False),
        sa.Column("delivery_snapshot", postgresql.JSONB(astext_type=sa.Text()), nullable=False),
        sa.Column("payment_method", sa.String(length=8), nullable=False),
        sa.CheckConstraint("total_paise >= 0", name="ck_invoice_total"),
        sa.ForeignKeyConstraint(
            ["entity_id"],
            ["legal_entities.id"],
        ),
        sa.ForeignKeyConstraint(
            ["issued_by"],
            ["users.id"],
        ),
        sa.ForeignKeyConstraint(
            ["order_id"],
            ["orders.id"],
        ),
        sa.ForeignKeyConstraint(
            ["policy_id"],
            ["invoice_document_policies.id"],
        ),
        sa.ForeignKeyConstraint(
            ["store_id"],
            ["stores.id"],
        ),
        sa.PrimaryKeyConstraint("id"),
        sa.UniqueConstraint("entity_id", "number", name="uq_invoice_document_number"),
        sa.UniqueConstraint("order_id"),
    )
    op.create_index(op.f("ix_invoices_store_id"), "invoices", ["store_id"], unique=False)
    op.create_table(
        "invoice_lines",
        sa.Column("id", sa.Uuid(), nullable=False),
        sa.Column("invoice_id", sa.Uuid(), nullable=False),
        sa.Column("order_item_id", sa.Uuid(), nullable=False),
        sa.Column("description", sa.String(length=200), nullable=False),
        sa.Column("quantity", sa.Integer(), nullable=False),
        sa.Column("unit_price_paise", sa.BigInteger(), nullable=False),
        sa.Column("gross_paise", sa.BigInteger(), nullable=False),
        sa.Column("tax_snapshot", postgresql.JSONB(astext_type=sa.Text()), nullable=False),
        sa.CheckConstraint("quantity > 0 AND gross_paise >= 0", name="ck_invoice_line_value"),
        sa.ForeignKeyConstraint(
            ["invoice_id"],
            ["invoices.id"],
        ),
        sa.ForeignKeyConstraint(
            ["order_item_id"],
            ["order_items.id"],
        ),
        sa.PrimaryKeyConstraint("id"),
        sa.UniqueConstraint("invoice_id", "order_item_id", name="uq_invoice_order_item"),
    )
    op.create_table(
        "support_cases",
        sa.Column("id", sa.Uuid(), nullable=False),
        sa.Column("order_id", sa.Uuid(), nullable=False),
        sa.Column("store_id", sa.Uuid(), nullable=False),
        sa.Column("customer_id", sa.Uuid(), nullable=False),
        sa.Column("order_item_id", sa.Uuid(), nullable=True),
        sa.Column("handler_id", sa.Uuid(), nullable=True),
        sa.Column("category", sa.String(length=24), nullable=False),
        sa.Column("state", sa.String(length=24), server_default="OPEN", nullable=False),
        sa.Column("revision", sa.Integer(), server_default="1", nullable=False),
        sa.Column(
            "created_at",
            sa.DateTime(timezone=True),
            server_default=sa.text("now()"),
            nullable=False,
        ),
        sa.CheckConstraint(
            "revision > 0 AND state IN ('OPEN','UNDER_REVIEW','WAITING_CUSTOMER',"
            "'RESOLUTION_PROPOSED','ESCALATED','RESOLVED','CLOSED')",
            name="ck_support_case_state",
        ),
        sa.ForeignKeyConstraint(
            ["customer_id"],
            ["customer_profiles.user_id"],
        ),
        sa.ForeignKeyConstraint(
            ["handler_id"],
            ["users.id"],
        ),
        sa.ForeignKeyConstraint(
            ["order_id", "store_id"],
            ["orders.id", "orders.store_id"],
        ),
        sa.ForeignKeyConstraint(
            ["order_item_id"],
            ["order_items.id"],
        ),
        sa.PrimaryKeyConstraint("id"),
    )
    op.create_index(
        "ix_support_case_customer", "support_cases", ["customer_id", "id"], unique=False
    )
    op.create_index(
        "ix_support_case_store_state", "support_cases", ["store_id", "state", "id"], unique=False
    )
    op.create_table(
        "support_case_decisions",
        sa.Column("id", sa.Uuid(), nullable=False),
        sa.Column("case_id", sa.Uuid(), nullable=False),
        sa.Column("actor_id", sa.Uuid(), nullable=False),
        sa.Column("kind", sa.String(length=20), nullable=False),
        sa.Column("reason", sa.String(length=500), nullable=False),
        sa.Column("refund_id", sa.Uuid(), nullable=True),
        sa.Column("request_id", sa.Uuid(), nullable=False),
        sa.Column(
            "created_at",
            sa.DateTime(timezone=True),
            server_default=sa.text("now()"),
            nullable=False,
        ),
        sa.CheckConstraint(
            "kind IN ('REFUND','OFFLINE_REFUND','EXPLANATION','RETURN_REVIEWED')",
            name="ck_support_case_decision_kind",
        ),
        sa.ForeignKeyConstraint(
            ["actor_id"],
            ["users.id"],
        ),
        sa.ForeignKeyConstraint(
            ["case_id"],
            ["support_cases.id"],
        ),
        sa.ForeignKeyConstraint(
            ["refund_id"],
            ["payment_refund_requests.id"],
        ),
        sa.PrimaryKeyConstraint("id"),
        sa.UniqueConstraint("refund_id"),
    )
    op.create_index(
        op.f("ix_support_case_decisions_case_id"),
        "support_case_decisions",
        ["case_id"],
        unique=False,
    )
    op.create_table(
        "support_case_events",
        sa.Column("id", sa.Uuid(), nullable=False),
        sa.Column("case_id", sa.Uuid(), nullable=False),
        sa.Column("actor_id", sa.Uuid(), nullable=False),
        sa.Column("from_state", sa.String(length=24), nullable=True),
        sa.Column("to_state", sa.String(length=24), nullable=False),
        sa.Column("reason", sa.String(length=120), nullable=False),
        sa.Column("request_id", sa.Uuid(), nullable=False),
        sa.Column(
            "created_at",
            sa.DateTime(timezone=True),
            server_default=sa.text("now()"),
            nullable=False,
        ),
        sa.ForeignKeyConstraint(
            ["actor_id"],
            ["users.id"],
        ),
        sa.ForeignKeyConstraint(
            ["case_id"],
            ["support_cases.id"],
        ),
        sa.PrimaryKeyConstraint("id"),
    )
    op.create_index(
        op.f("ix_support_case_events_case_id"), "support_case_events", ["case_id"], unique=False
    )
    op.create_table(
        "support_case_messages",
        sa.Column("id", sa.Uuid(), nullable=False),
        sa.Column("case_id", sa.Uuid(), nullable=False),
        sa.Column("author_id", sa.Uuid(), nullable=False),
        sa.Column("visibility", sa.String(length=10), nullable=False),
        sa.Column("message", sa.String(length=2000), nullable=False),
        sa.Column(
            "created_at",
            sa.DateTime(timezone=True),
            server_default=sa.text("now()"),
            nullable=False,
        ),
        sa.CheckConstraint(
            "visibility IN ('CUSTOMER','INTERNAL')", name="ck_support_case_visibility"
        ),
        sa.ForeignKeyConstraint(
            ["author_id"],
            ["users.id"],
        ),
        sa.ForeignKeyConstraint(
            ["case_id"],
            ["support_cases.id"],
        ),
        sa.PrimaryKeyConstraint("id"),
    )
    op.create_index(
        op.f("ix_support_case_messages_case_id"), "support_case_messages", ["case_id"], unique=False
    )
    op.create_table(
        "support_offline_refunds",
        sa.Column("id", sa.Uuid(), nullable=False),
        sa.Column("case_id", sa.Uuid(), nullable=False),
        sa.Column("order_id", sa.Uuid(), nullable=False),
        sa.Column("requested_by", sa.Uuid(), nullable=False),
        sa.Column("confirmed_by", sa.Uuid(), nullable=True),
        sa.Column("amount_paise", sa.BigInteger(), nullable=False),
        sa.Column("payout_ref", sa.String(length=96), nullable=True),
        sa.Column("confirmed_at", sa.DateTime(timezone=True), nullable=True),
        sa.Column(
            "requested_at",
            sa.DateTime(timezone=True),
            server_default=sa.text("now()"),
            nullable=False,
        ),
        sa.CheckConstraint(
            "amount_paise > 0 AND"
            " ((confirmed_by IS NULL AND confirmed_at IS NULL AND payout_ref IS NULL)"
            " OR (confirmed_by IS NOT NULL AND confirmed_at IS NOT NULL"
            " AND payout_ref IS NOT NULL))",
            name="ck_support_offline_refund_settlement",
        ),
        sa.ForeignKeyConstraint(
            ["case_id"],
            ["support_cases.id"],
        ),
        sa.ForeignKeyConstraint(
            ["confirmed_by"],
            ["users.id"],
        ),
        sa.ForeignKeyConstraint(
            ["order_id"],
            ["orders.id"],
        ),
        sa.ForeignKeyConstraint(
            ["requested_by"],
            ["users.id"],
        ),
        sa.PrimaryKeyConstraint("id"),
        sa.UniqueConstraint("payout_ref"),
    )
    op.create_index(
        op.f("ix_support_offline_refunds_case_id"),
        "support_offline_refunds",
        ["case_id"],
        unique=False,
    )
    op.create_index(
        op.f("ix_support_offline_refunds_order_id"),
        "support_offline_refunds",
        ["order_id"],
        unique=False,
    )
    op.create_table(
        "invoice_credit_notes",
        sa.Column("id", sa.Uuid(), nullable=False),
        sa.Column("invoice_id", sa.Uuid(), nullable=False),
        sa.Column("entity_id", sa.Uuid(), nullable=False),
        sa.Column("refund_id", sa.Uuid(), nullable=True),
        sa.Column("offline_refund_id", sa.Uuid(), nullable=True),
        sa.Column("number", sa.String(length=32), nullable=False),
        sa.Column("issued_by", sa.Uuid(), nullable=False),
        sa.Column("issued_at", sa.DateTime(timezone=True), nullable=False),
        sa.Column("amount_paise", sa.BigInteger(), nullable=False),
        sa.Column("reason", sa.String(length=120), nullable=False),
        sa.Column("review_ref", sa.String(length=120), nullable=False),
        sa.Column("delivery_adjustment", postgresql.JSONB(astext_type=sa.Text()), nullable=False),
        sa.CheckConstraint(
            "amount_paise > 0 AND (refund_id IS NULL) <> (offline_refund_id IS NULL)",
            name="ck_credit_note_amount",
        ),
        sa.ForeignKeyConstraint(
            ["entity_id"],
            ["legal_entities.id"],
        ),
        sa.ForeignKeyConstraint(
            ["invoice_id"],
            ["invoices.id"],
        ),
        sa.ForeignKeyConstraint(
            ["issued_by"],
            ["users.id"],
        ),
        sa.ForeignKeyConstraint(
            ["offline_refund_id"],
            ["support_offline_refunds.id"],
        ),
        sa.ForeignKeyConstraint(
            ["refund_id"],
            ["payment_refund_requests.id"],
        ),
        sa.PrimaryKeyConstraint("id"),
        sa.UniqueConstraint("entity_id", "number", name="uq_credit_note_document_number"),
        sa.UniqueConstraint("offline_refund_id"),
        sa.UniqueConstraint("refund_id"),
    )
    op.create_index(
        op.f("ix_invoice_credit_notes_invoice_id"),
        "invoice_credit_notes",
        ["invoice_id"],
        unique=False,
    )
    op.create_table(
        "invoice_credit_lines",
        sa.Column("credit_id", sa.Uuid(), nullable=False),
        sa.Column("invoice_line_id", sa.Uuid(), nullable=False),
        sa.Column("quantity", sa.Integer(), nullable=False),
        sa.Column("adjustment", postgresql.JSONB(astext_type=sa.Text()), nullable=False),
        sa.CheckConstraint("quantity >= 0", name="ck_credit_note_line_quantity"),
        sa.ForeignKeyConstraint(
            ["credit_id"],
            ["invoice_credit_notes.id"],
        ),
        sa.ForeignKeyConstraint(
            ["invoice_line_id"],
            ["invoice_lines.id"],
        ),
        sa.PrimaryKeyConstraint("credit_id", "invoice_line_id"),
    )
    op.add_column(
        "product_tax_profiles",
        sa.Column("cess_bps", sa.Integer(), server_default="0", nullable=False),
    )
    op.create_check_constraint(
        "ck_product_tax_cess", "product_tax_profiles", "cess_bps BETWEEN 0 AND 10000"
    )
    for table in (
        "invoice_document_policies",
        "invoices",
        "invoice_lines",
        "invoice_credit_notes",
        "invoice_credit_lines",
        "support_case_messages",
        "support_case_events",
        "support_case_decisions",
    ):
        op.execute(f"""
            CREATE TRIGGER business_append_only BEFORE UPDATE OR DELETE OR TRUNCATE ON {table}
            FOR EACH STATEMENT EXECUTE FUNCTION reject_stock_movement_changes()
        """)
    for table, arguments in (
        ("invoice_document_sequences", "'last_number'"),
        ("product_media", "'state','approved_by'"),
        ("support_cases", "'state','revision','handler_id'"),
        ("support_offline_refunds", "'confirmed_by','confirmed_at','payout_ref'"),
    ):
        op.execute(f"""
            CREATE TRIGGER business_immutable BEFORE UPDATE OR DELETE ON {table}
            FOR EACH ROW EXECUTE FUNCTION protect_commerce_snapshot({arguments})
        """)
        op.execute(f"""
            CREATE TRIGGER business_no_truncate BEFORE TRUNCATE ON {table}
            FOR EACH STATEMENT EXECUTE FUNCTION reject_stock_movement_changes()
        """)


def downgrade() -> None:
    op.execute("""
        DO $$
        BEGIN
            IF EXISTS (SELECT 1 FROM invoice_document_policies)
                OR EXISTS (SELECT 1 FROM product_media)
                OR EXISTS (SELECT 1 FROM support_cases)
                OR EXISTS (SELECT 1 FROM product_tax_profiles WHERE cess_bps <> 0)
            THEN
                RAISE EXCEPTION 'Business operations downgrade would remove approved records';
            END IF;
        END;
        $$;
    """)
    op.drop_constraint("ck_product_tax_cess", "product_tax_profiles", type_="check")
    op.drop_column("product_tax_profiles", "cess_bps")
    op.drop_table("invoice_credit_lines")
    op.drop_index(op.f("ix_invoice_credit_notes_invoice_id"), table_name="invoice_credit_notes")
    op.drop_table("invoice_credit_notes")
    op.drop_index(op.f("ix_support_offline_refunds_order_id"), table_name="support_offline_refunds")
    op.drop_index(op.f("ix_support_offline_refunds_case_id"), table_name="support_offline_refunds")
    op.drop_table("support_offline_refunds")
    op.drop_index(op.f("ix_support_case_messages_case_id"), table_name="support_case_messages")
    op.drop_table("support_case_messages")
    op.drop_index(op.f("ix_support_case_events_case_id"), table_name="support_case_events")
    op.drop_table("support_case_events")
    op.drop_index(op.f("ix_support_case_decisions_case_id"), table_name="support_case_decisions")
    op.drop_table("support_case_decisions")
    op.drop_index("ix_support_case_store_state", table_name="support_cases")
    op.drop_index("ix_support_case_customer", table_name="support_cases")
    op.drop_table("support_cases")
    op.drop_table("invoice_lines")
    op.drop_index(op.f("ix_invoices_store_id"), table_name="invoices")
    op.drop_table("invoices")
    op.drop_index("ix_product_media_listing", table_name="product_media")
    op.drop_table("product_media")
    op.drop_table("invoice_document_policies")
    op.drop_table("invoice_document_sequences")
