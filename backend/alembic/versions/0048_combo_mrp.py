"""Validate virtual offer prices against current store component MRPs."""

from alembic import op

revision = "0048_combo_mrp"
down_revision = "0047_cart_display"
branch_labels = None
depends_on = None


def _price_guard(mrp):
    op.execute(f"""
        CREATE OR REPLACE FUNCTION validate_store_price_interval() RETURNS trigger
        LANGUAGE plpgsql AS $$
        BEGIN
            PERFORM id FROM store_listings WHERE id = NEW.listing_id FOR NO KEY UPDATE;
            IF NOT EXISTS (
                SELECT 1 FROM product_versions v JOIN skus k ON k.id = v.sku_id
                WHERE v.id = NEW.product_version_id AND v.sku_id = NEW.sku_id
                AND ({mrp}) >= NEW.price_paise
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


def upgrade():
    _price_guard("""
        CASE WHEN k.product_type IN ('CUSTOM_COMBO', 'PROMOTIONAL_COMBO')
                  AND k.combo_revision > 0 AND starts_with(k.sku_code, 'COMBO-')
        THEN (
            SELECT CASE WHEN count(*) = count(part.mrp_paise)
                        THEN sum(c.quantity::bigint * part.mrp_paise) END
            FROM sku_combo_components c
            JOIN store_listings parent ON parent.id = NEW.listing_id
            LEFT JOIN store_listings child ON child.store_id = parent.store_id
                AND child.sku_id = c.component_sku_id AND child.enabled
            LEFT JOIN product_versions part ON part.id = child.product_version_id
            WHERE c.combo_sku_id = k.id
        ) ELSE v.mrp_paise END
    """)


def downgrade():
    _price_guard("v.mrp_paise")
