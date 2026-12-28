from alembic import op

revision = "0045_home_banners"
down_revision = "0044_combo_tax_policy"
branch_labels = None
depends_on = None


def upgrade():
    op.execute("""CREATE TABLE home_banners (
        id uuid PRIMARY KEY, store_id uuid NOT NULL REFERENCES stores(id),
        version_id uuid NOT NULL REFERENCES product_versions(id),
        created_by uuid NOT NULL REFERENCES users(id), starts_at timestamptz NOT NULL,
        ends_at timestamptz NOT NULL CHECK (ends_at > starts_at),
        stopped boolean NOT NULL, artwork bytea NOT NULL)""")
    op.create_index("ix_home_banners_store_id", "home_banners", ["store_id"])


def downgrade():
    op.drop_table("home_banners")
