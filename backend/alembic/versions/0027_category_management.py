"""Store-scoped category requests and initial stationery taxonomy."""

import sqlalchemy as sa

from alembic import op

revision = "0027_category_management"
down_revision = "0026_price_supersession"
branch_labels = None
depends_on = None


def upgrade():
    op.create_table(
        "category_requests",
        sa.Column("id", sa.Uuid(), primary_key=True),
        sa.Column("store_id", sa.Uuid(), sa.ForeignKey("stores.id"), nullable=False),
        sa.Column("requested_by", sa.Uuid(), sa.ForeignKey("users.id"), nullable=False),
        sa.Column("name", sa.String(120), nullable=False),
        sa.Column("parent_id", sa.Uuid(), sa.ForeignKey("categories.id")),
        sa.Column("reason", sa.String(500), nullable=False),
        sa.Column("status", sa.String(12), nullable=False, server_default="PENDING"),
        sa.Column("category_id", sa.Uuid(), sa.ForeignKey("categories.id")),
        sa.Column("decided_by", sa.Uuid(), sa.ForeignKey("users.id")),
        sa.Column("decision_reason", sa.String(500)),
        sa.Column(
            "created_at", sa.DateTime(timezone=True), nullable=False, server_default=sa.func.now()
        ),
        sa.Column("decided_at", sa.DateTime(timezone=True)),
        sa.CheckConstraint(
            "status IN ('PENDING','APPROVED','REJECTED')", name="ck_category_request_status"
        ),
    )
    op.create_index("ix_category_requests_store_id", "category_requests", ["store_id"])
    # Stable codes; never modify existing product versions.
    op.execute("""
        INSERT INTO categories(id,code,name,is_active)
        VALUES ('7b211a3b-7f7b-4eca-bd60-e66f6c981111','CAT_STATIONERY','Stationery & Office',true)
        ON CONFLICT(code) DO NOTHING
    """)
    op.execute("""
        INSERT INTO categories(id,code,name,parent_id,is_active)
        SELECT '7b211a3b-7f7b-4eca-bd60-e66f6c981112','CAT_ADHESIVES','Adhesives',id,true
        FROM categories WHERE code='CAT_STATIONERY' ON CONFLICT(code) DO NOTHING
    """)
    op.execute("""
        INSERT INTO category_publication_policies
          (category_id,min_shelf_life_days,expiry_required,declarations,revision)
        SELECT id,0,false,'{"manufacturer":["CAPTURED"]}'::jsonb,1
        FROM categories WHERE code IN ('CAT_STATIONERY','CAT_ADHESIVES')
        ON CONFLICT(category_id) DO NOTHING
    """)


def downgrade():
    raise RuntimeError("Category history must be preserved.")
