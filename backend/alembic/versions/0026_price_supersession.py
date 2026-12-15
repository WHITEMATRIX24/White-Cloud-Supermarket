"""Preserve original price history while permitting explicit current-price replacement."""

import sqlalchemy as sa

from alembic import op

revision = "0026_price_supersession"
down_revision = "0025_supplier_onboarding"
branch_labels = None
depends_on = None


def upgrade():
    op.create_table(
        "store_price_supersessions",
        sa.Column(
            "price_id", sa.Uuid(), sa.ForeignKey("store_price_versions.id"), primary_key=True
        ),
        sa.Column("effective_at", sa.DateTime(timezone=True), nullable=False),
        sa.Column("actor_user_id", sa.Uuid(), sa.ForeignKey("users.id"), nullable=False),
        sa.Column("reason", sa.String(500), nullable=False),
    )
    op.execute("""
        CREATE TRIGGER publication_history_immutable
        BEFORE UPDATE OR DELETE OR TRUNCATE ON store_price_supersessions
        FOR EACH STATEMENT EXECUTE FUNCTION reject_publication_history_changes()
    """)
    op.execute("""
        CREATE FUNCTION validate_price_supersession() RETURNS trigger LANGUAGE plpgsql AS $$
        DECLARE old_price store_price_versions%ROWTYPE;
        BEGIN
            SELECT * INTO STRICT old_price FROM store_price_versions WHERE id=NEW.price_id;
            PERFORM id FROM store_listings WHERE id=old_price.listing_id FOR NO KEY UPDATE;
            IF NEW.effective_at <= old_price.starts_at OR NEW.effective_at >= old_price.ends_at THEN
                RAISE EXCEPTION 'Supersession outside original price interval'
                    USING ERRCODE = '23514';
            END IF;
            RETURN NEW;
        END;
        $$
    """)
    op.execute("""
        CREATE TRIGGER check_price_supersession
        BEFORE INSERT ON store_price_supersessions
        FOR EACH ROW EXECUTE FUNCTION validate_price_supersession()
    """)
    op.execute("""
        CREATE OR REPLACE FUNCTION validate_store_price_interval() RETURNS trigger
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
                SELECT 1 FROM store_price_versions p
                LEFT JOIN store_price_supersessions s ON s.price_id = p.id
                WHERE p.listing_id = NEW.listing_id
                AND p.starts_at < NEW.ends_at
                AND COALESCE(s.effective_at, p.ends_at) > NEW.starts_at
            ) THEN
                RAISE EXCEPTION 'Overlapping store price intervals' USING ERRCODE = '23514';
            END IF;
            RETURN NEW;
        END;
        $$
    """)


def downgrade():
    raise RuntimeError("Downgrade would discard append-only price correction history.")
