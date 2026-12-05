"""Add store-scoped catalogue approval, evidence, verification and publication."""

import sqlalchemy as sa
from sqlalchemy.dialects import postgresql

from alembic import op

revision = "0008_catalogue_publication"
down_revision = "0007_customer_otp"
branch_labels = None
depends_on = None

IMMUTABLE_TABLES = (
    "product_data_decisions",
    "product_authenticity_decisions",
    "lot_authenticity_decisions",
    "store_price_versions",
    "product_version_origins",
    "product_version_contributors",
    "evidence_objects",
    "evidence_bundles",
    "evidence_bundle_items",
)


def upgrade() -> None:
    op.create_table(
        "category_publication_policies",
        sa.Column("category_id", sa.Uuid(), nullable=False),
        sa.Column("min_shelf_life_days", sa.Integer(), nullable=False),
        sa.Column("expiry_required", sa.Boolean(), nullable=False),
        sa.Column("declarations", postgresql.JSONB(astext_type=sa.Text()), nullable=False),
        sa.Column("revision", sa.Integer(), server_default="1", nullable=False),
        sa.CheckConstraint("revision > 0", name="ck_category_policy_revision"),
        sa.CheckConstraint(
            "jsonb_typeof(declarations) = 'object'", name="ck_category_declaration_policy"
        ),
        sa.CheckConstraint("min_shelf_life_days >= 0", name="ck_category_min_shelf_life"),
        sa.ForeignKeyConstraint(
            ["category_id"],
            ["categories.id"],
        ),
        sa.PrimaryKeyConstraint("category_id"),
    )
    op.create_table(
        "publication_commands",
        sa.Column("actor_user_id", sa.Uuid(), nullable=False),
        sa.Column("request_id", sa.Uuid(), nullable=False),
        sa.Column("fingerprint", sa.String(length=64), nullable=False),
        sa.Column(
            "result", postgresql.JSONB(none_as_null=True, astext_type=sa.Text()), nullable=True
        ),
        sa.Column(
            "created_at",
            sa.DateTime(timezone=True),
            server_default=sa.text("now()"),
            nullable=False,
        ),
        sa.ForeignKeyConstraint(
            ["actor_user_id"],
            ["users.id"],
        ),
        sa.PrimaryKeyConstraint("actor_user_id", "request_id"),
    )
    op.create_table(
        "evidence_bundles",
        sa.Column("id", sa.Uuid(), nullable=False),
        sa.Column("store_id", sa.Uuid(), nullable=False),
        sa.ForeignKeyConstraint(
            ["store_id"],
            ["stores.id"],
        ),
        sa.PrimaryKeyConstraint("id"),
        sa.UniqueConstraint("id", "store_id", name="uq_evidence_bundle_store"),
    )
    op.create_table(
        "evidence_objects",
        sa.Column("id", sa.Uuid(), nullable=False),
        sa.Column("store_id", sa.Uuid(), nullable=False),
        sa.Column("uploaded_by", sa.Uuid(), nullable=False),
        sa.Column("category", sa.String(length=24), nullable=False),
        sa.Column("object_key", sa.String(length=256), nullable=False),
        sa.Column("content_type", sa.String(length=64), nullable=False),
        sa.Column("size_bytes", sa.Integer(), nullable=False),
        sa.Column("checksum_sha256", sa.String(length=64), nullable=False),
        sa.Column(
            "created_at",
            sa.DateTime(timezone=True),
            server_default=sa.text("now()"),
            nullable=False,
        ),
        sa.CheckConstraint(
            "category IN ('LABEL', 'PRODUCT_IMAGE', 'PRODUCT', 'LOT', 'INVOICE')",
            name="ck_evidence_category",
        ),
        sa.CheckConstraint("size_bytes > 0", name="ck_evidence_size"),
        sa.ForeignKeyConstraint(
            ["store_id"],
            ["stores.id"],
        ),
        sa.ForeignKeyConstraint(
            ["uploaded_by"],
            ["users.id"],
        ),
        sa.PrimaryKeyConstraint("id"),
        sa.UniqueConstraint("id", "store_id", name="uq_evidence_object_store"),
        sa.UniqueConstraint("object_key"),
    )
    op.create_index(
        op.f("ix_evidence_objects_store_id"), "evidence_objects", ["store_id"], unique=False
    )
    op.create_table(
        "evidence_bundle_items",
        sa.Column("bundle_id", sa.Uuid(), nullable=False),
        sa.Column("evidence_id", sa.Uuid(), nullable=False),
        sa.Column("store_id", sa.Uuid(), nullable=False),
        sa.ForeignKeyConstraint(
            ["bundle_id", "store_id"],
            ["evidence_bundles.id", "evidence_bundles.store_id"],
        ),
        sa.ForeignKeyConstraint(
            ["evidence_id", "store_id"],
            ["evidence_objects.id", "evidence_objects.store_id"],
        ),
        sa.PrimaryKeyConstraint("bundle_id", "evidence_id"),
    )
    op.create_table(
        "product_authenticity_decisions",
        sa.Column("id", sa.Uuid(), nullable=False),
        sa.Column("product_version_id", sa.Uuid(), nullable=False),
        sa.Column("store_id", sa.Uuid(), nullable=False),
        sa.Column("outcome", sa.String(length=16), nullable=False),
        sa.Column("reason", sa.String(length=500), nullable=False),
        sa.Column("risk_reasons", postgresql.JSONB(astext_type=sa.Text()), nullable=False),
        sa.Column("evidence_bundle_id", sa.Uuid(), nullable=False),
        sa.Column("previous_id", sa.Uuid(), nullable=True),
        sa.Column("actor_user_id", sa.Uuid(), nullable=False),
        sa.Column("request_id", sa.Uuid(), nullable=False),
        sa.Column(
            "decided_at",
            sa.DateTime(timezone=True),
            server_default=sa.text("now()"),
            nullable=False,
        ),
        sa.CheckConstraint(
            "outcome IN ('VERIFIED', 'HELD', 'REJECTED')", name="ck_product_auth_outcome"
        ),
        sa.CheckConstraint("id <> previous_id", name="ck_product_auth_no_self_reference"),
        sa.CheckConstraint(
            "jsonb_typeof(risk_reasons) = 'array'"
            " AND (outcome <> 'VERIFIED' OR risk_reasons = '[]'::jsonb)",
            name="ck_product_auth_risk",
        ),
        sa.ForeignKeyConstraint(
            ["actor_user_id"],
            ["users.id"],
        ),
        sa.ForeignKeyConstraint(
            ["evidence_bundle_id", "store_id"],
            ["evidence_bundles.id", "evidence_bundles.store_id"],
        ),
        sa.ForeignKeyConstraint(
            ["previous_id", "product_version_id", "store_id"],
            [
                "product_authenticity_decisions.id",
                "product_authenticity_decisions.product_version_id",
                "product_authenticity_decisions.store_id",
            ],
        ),
        sa.ForeignKeyConstraint(
            ["product_version_id"],
            ["product_versions.id"],
        ),
        sa.ForeignKeyConstraint(
            ["store_id"],
            ["stores.id"],
        ),
        sa.PrimaryKeyConstraint("id"),
        sa.UniqueConstraint("id", "product_version_id", "store_id", name="uq_product_auth_scope"),
        sa.UniqueConstraint("previous_id", name="uq_product_auth_successor"),
    )
    op.create_index(
        "uq_product_auth_first",
        "product_authenticity_decisions",
        ["product_version_id", "store_id"],
        unique=True,
        postgresql_where=sa.text("previous_id IS NULL"),
    )
    op.create_table(
        "product_data_decisions",
        sa.Column("id", sa.Uuid(), nullable=False),
        sa.Column("product_version_id", sa.Uuid(), nullable=False),
        sa.Column("store_id", sa.Uuid(), nullable=False),
        sa.Column("outcome", sa.String(length=24), nullable=False),
        sa.Column("actor_user_id", sa.Uuid(), nullable=False),
        sa.Column("reason", sa.String(length=500), nullable=False),
        sa.Column("evidence_bundle_id", sa.Uuid(), nullable=False),
        sa.Column("previous_id", sa.Uuid(), nullable=True),
        sa.Column("request_id", sa.Uuid(), nullable=False),
        sa.Column(
            "decided_at",
            sa.DateTime(timezone=True),
            server_default=sa.text("now()"),
            nullable=False,
        ),
        sa.CheckConstraint(
            "outcome IN ('APPROVED', 'REJECTED', 'CORRECTION_REQUESTED')",
            name="ck_product_data_outcome",
        ),
        sa.CheckConstraint("id <> previous_id", name="ck_product_data_no_self_reference"),
        sa.ForeignKeyConstraint(
            ["actor_user_id"],
            ["users.id"],
        ),
        sa.ForeignKeyConstraint(
            ["evidence_bundle_id", "store_id"],
            ["evidence_bundles.id", "evidence_bundles.store_id"],
        ),
        sa.ForeignKeyConstraint(
            ["previous_id", "product_version_id", "store_id"],
            [
                "product_data_decisions.id",
                "product_data_decisions.product_version_id",
                "product_data_decisions.store_id",
            ],
        ),
        sa.ForeignKeyConstraint(
            ["product_version_id"],
            ["product_versions.id"],
        ),
        sa.ForeignKeyConstraint(
            ["store_id"],
            ["stores.id"],
        ),
        sa.PrimaryKeyConstraint("id"),
        sa.UniqueConstraint(
            "id", "product_version_id", "store_id", name="uq_product_data_decision_scope"
        ),
        sa.UniqueConstraint("previous_id", name="uq_product_data_successor"),
    )
    op.create_index(
        "uq_product_data_first",
        "product_data_decisions",
        ["product_version_id", "store_id"],
        unique=True,
        postgresql_where=sa.text("previous_id IS NULL"),
    )
    op.create_table(
        "product_version_contributors",
        sa.Column("product_version_id", sa.Uuid(), nullable=False),
        sa.Column("user_id", sa.Uuid(), nullable=False),
        sa.ForeignKeyConstraint(
            ["product_version_id"],
            ["product_versions.id"],
        ),
        sa.ForeignKeyConstraint(
            ["user_id"],
            ["users.id"],
        ),
        sa.PrimaryKeyConstraint("product_version_id", "user_id"),
    )
    op.create_table(
        "product_version_origins",
        sa.Column("product_version_id", sa.Uuid(), nullable=False),
        sa.Column("sku_id", sa.Uuid(), nullable=False),
        sa.Column("store_id", sa.Uuid(), nullable=False),
        sa.Column("predecessor_id", sa.Uuid(), nullable=False),
        sa.CheckConstraint(
            "product_version_id <> predecessor_id", name="ck_product_origin_predecessor"
        ),
        sa.ForeignKeyConstraint(
            ["predecessor_id", "sku_id"],
            ["product_versions.id", "product_versions.sku_id"],
        ),
        sa.ForeignKeyConstraint(
            ["product_version_id", "sku_id"],
            ["product_versions.id", "product_versions.sku_id"],
        ),
        sa.ForeignKeyConstraint(
            ["store_id"],
            ["stores.id"],
        ),
        sa.PrimaryKeyConstraint("product_version_id"),
    )
    op.create_index(
        op.f("ix_product_version_origins_store_id"),
        "product_version_origins",
        ["store_id"],
        unique=False,
    )
    op.create_table(
        "store_listings",
        sa.Column("id", sa.Uuid(), nullable=False),
        sa.Column("store_id", sa.Uuid(), nullable=False),
        sa.Column("sku_id", sa.Uuid(), nullable=False),
        sa.Column("product_version_id", sa.Uuid(), nullable=False),
        sa.Column("enabled", sa.Boolean(), server_default=sa.text("false"), nullable=False),
        sa.Column("revision", sa.Integer(), server_default="0", nullable=False),
        sa.CheckConstraint("revision >= 0", name="ck_store_listing_revision"),
        sa.ForeignKeyConstraint(
            ["product_version_id", "sku_id"],
            ["product_versions.id", "product_versions.sku_id"],
        ),
        sa.ForeignKeyConstraint(
            ["sku_id"],
            ["skus.id"],
        ),
        sa.ForeignKeyConstraint(
            ["store_id"],
            ["stores.id"],
        ),
        sa.PrimaryKeyConstraint("id"),
        sa.UniqueConstraint("id", "sku_id", name="uq_store_listing_id_sku"),
        sa.UniqueConstraint("store_id", "sku_id", name="uq_store_listing_sku"),
    )
    op.create_unique_constraint(
        "uq_lots_auth_scope", "lots", ["id", "store_id", "product_version_id"]
    )
    op.create_table(
        "lot_authenticity_decisions",
        sa.Column("lot_id", sa.Uuid(), nullable=False),
        sa.Column("id", sa.Uuid(), nullable=False),
        sa.Column("product_version_id", sa.Uuid(), nullable=False),
        sa.Column("store_id", sa.Uuid(), nullable=False),
        sa.Column("outcome", sa.String(length=16), nullable=False),
        sa.Column("reason", sa.String(length=500), nullable=False),
        sa.Column("risk_reasons", postgresql.JSONB(astext_type=sa.Text()), nullable=False),
        sa.Column("evidence_bundle_id", sa.Uuid(), nullable=False),
        sa.Column("previous_id", sa.Uuid(), nullable=True),
        sa.Column("actor_user_id", sa.Uuid(), nullable=False),
        sa.Column("request_id", sa.Uuid(), nullable=False),
        sa.Column(
            "decided_at",
            sa.DateTime(timezone=True),
            server_default=sa.text("now()"),
            nullable=False,
        ),
        sa.CheckConstraint(
            "outcome IN ('VERIFIED', 'HELD', 'REJECTED', 'RELEASED')", name="ck_lot_auth_outcome"
        ),
        sa.CheckConstraint("id <> previous_id", name="ck_lot_auth_no_self_reference"),
        sa.CheckConstraint(
            "jsonb_typeof(risk_reasons) = 'array'"
            " AND (outcome NOT IN ('VERIFIED', 'RELEASED') OR risk_reasons = '[]'::jsonb)",
            name="ck_lot_auth_risk",
        ),
        sa.ForeignKeyConstraint(
            ["actor_user_id"],
            ["users.id"],
        ),
        sa.ForeignKeyConstraint(
            ["evidence_bundle_id", "store_id"],
            ["evidence_bundles.id", "evidence_bundles.store_id"],
        ),
        sa.ForeignKeyConstraint(
            ["lot_id", "store_id", "product_version_id"],
            ["lots.id", "lots.store_id", "lots.product_version_id"],
        ),
        sa.ForeignKeyConstraint(
            ["previous_id", "lot_id"],
            ["lot_authenticity_decisions.id", "lot_authenticity_decisions.lot_id"],
        ),
        sa.ForeignKeyConstraint(
            ["product_version_id"],
            ["product_versions.id"],
        ),
        sa.ForeignKeyConstraint(
            ["store_id"],
            ["stores.id"],
        ),
        sa.PrimaryKeyConstraint("id"),
        sa.UniqueConstraint("id", "lot_id", name="uq_lot_auth_scope"),
        sa.UniqueConstraint("previous_id", name="uq_lot_auth_successor"),
    )
    op.create_index(
        "uq_lot_auth_first",
        "lot_authenticity_decisions",
        ["lot_id"],
        unique=True,
        postgresql_where=sa.text("previous_id IS NULL"),
    )
    op.create_table(
        "store_price_versions",
        sa.Column("id", sa.Uuid(), nullable=False),
        sa.Column("listing_id", sa.Uuid(), nullable=False),
        sa.Column("sku_id", sa.Uuid(), nullable=False),
        sa.Column("product_version_id", sa.Uuid(), nullable=False),
        sa.Column("price_paise", sa.Integer(), nullable=False),
        sa.Column("currency", sa.String(length=3), nullable=False),
        sa.Column("starts_at", sa.DateTime(timezone=True), nullable=False),
        sa.Column("ends_at", sa.DateTime(timezone=True), nullable=False),
        sa.Column("actor_user_id", sa.Uuid(), nullable=False),
        sa.Column("reason", sa.String(length=500), nullable=False),
        sa.Column(
            "created_at",
            sa.DateTime(timezone=True),
            server_default=sa.text("now()"),
            nullable=False,
        ),
        sa.CheckConstraint("price_paise >= 0 AND currency = 'INR'", name="ck_store_price_amount"),
        sa.CheckConstraint("starts_at < ends_at", name="ck_store_price_interval"),
        sa.ForeignKeyConstraint(
            ["actor_user_id"],
            ["users.id"],
        ),
        sa.ForeignKeyConstraint(
            ["listing_id", "sku_id"],
            ["store_listings.id", "store_listings.sku_id"],
        ),
        sa.ForeignKeyConstraint(
            ["product_version_id", "sku_id"],
            ["product_versions.id", "product_versions.sku_id"],
        ),
        sa.PrimaryKeyConstraint("id"),
    )
    op.create_index(
        "ix_store_price_schedule",
        "store_price_versions",
        ["listing_id", "starts_at", "ends_at"],
        unique=False,
    )
    op.create_index(
        "ix_lots_store_version", "lots", ["store_id", "product_version_id"], unique=False
    )
    op.execute("""
        CREATE FUNCTION reject_publication_history_changes() RETURNS trigger
        LANGUAGE plpgsql AS $$
        BEGIN
            RAISE EXCEPTION 'Publication history is append-only' USING ERRCODE = '55000';
        END;
        $$
    """)
    for table in IMMUTABLE_TABLES:
        op.execute(f"""
            CREATE TRIGGER publication_history_immutable
            BEFORE UPDATE OR DELETE OR TRUNCATE ON {table}
            FOR EACH STATEMENT EXECUTE FUNCTION reject_publication_history_changes()
        """)
    op.execute("""
        CREATE FUNCTION validate_store_price_interval() RETURNS trigger
        LANGUAGE plpgsql AS $$
        BEGIN
            PERFORM id FROM store_listings WHERE id = NEW.listing_id FOR NO KEY UPDATE;
            IF NOT EXISTS (
                SELECT 1 FROM product_versions
                WHERE id = NEW.product_version_id AND mrp_paise >= NEW.price_paise
            ) THEN
                RAISE EXCEPTION 'Price exceeds or lacks applicable MRP' USING ERRCODE = '23514';
            END IF;
            IF EXISTS (
                SELECT 1 FROM store_price_versions
                WHERE listing_id = NEW.listing_id
                AND starts_at < NEW.ends_at AND ends_at > NEW.starts_at
            ) THEN
                RAISE EXCEPTION 'Overlapping store price intervals' USING ERRCODE = '23514';
            END IF;
            RETURN NEW;
        END;
        $$
    """)
    op.execute("""
        CREATE TRIGGER check_price_interval
        BEFORE INSERT ON store_price_versions
        FOR EACH ROW EXECUTE FUNCTION validate_store_price_interval()
    """)


def downgrade() -> None:
    op.drop_index("ix_lots_store_version", table_name="lots")
    op.drop_index("ix_store_price_schedule", table_name="store_price_versions")
    op.drop_table("store_price_versions")
    op.drop_index(
        "uq_lot_auth_first",
        table_name="lot_authenticity_decisions",
        postgresql_where=sa.text("previous_id IS NULL"),
    )
    op.drop_table("lot_authenticity_decisions")
    op.drop_constraint("uq_lots_auth_scope", "lots", type_="unique")
    op.drop_table("store_listings")
    op.drop_index(op.f("ix_product_version_origins_store_id"), table_name="product_version_origins")
    op.drop_table("product_version_origins")
    op.drop_table("product_version_contributors")
    op.drop_index(
        "uq_product_data_first",
        table_name="product_data_decisions",
        postgresql_where=sa.text("previous_id IS NULL"),
    )
    op.drop_table("product_data_decisions")
    op.drop_index(
        "uq_product_auth_first",
        table_name="product_authenticity_decisions",
        postgresql_where=sa.text("previous_id IS NULL"),
    )
    op.drop_table("product_authenticity_decisions")
    op.drop_table("evidence_bundle_items")
    op.drop_index(op.f("ix_evidence_objects_store_id"), table_name="evidence_objects")
    op.drop_table("evidence_objects")
    op.drop_table("evidence_bundles")
    op.drop_table("publication_commands")
    op.drop_table("category_publication_policies")
    op.execute("DROP FUNCTION validate_store_price_interval()")
    op.execute("DROP FUNCTION reject_publication_history_changes()")
