"""Create the stores and postal-code coverage schema.

Revision ID: 0001_platform_serviceability
Revises: None
"""

import sqlalchemy as sa

from alembic import op

revision = "0001_platform_serviceability"
down_revision = None
branch_labels = None
depends_on = None


def upgrade() -> None:
    op.create_table(
        "legal_entities",
        sa.Column("id", sa.Uuid(), nullable=False),
        sa.Column("code", sa.String(32), nullable=False),
        sa.Column("legal_name", sa.String(200), nullable=False),
        sa.Column("is_active", sa.Boolean(), server_default=sa.true(), nullable=False),
        sa.PrimaryKeyConstraint("id"),
        sa.UniqueConstraint("code"),
    )
    op.create_table(
        "stores",
        sa.Column("id", sa.Uuid(), nullable=False),
        sa.Column("legal_entity_id", sa.Uuid(), nullable=False),
        sa.Column("code", sa.String(32), nullable=False),
        sa.Column("name", sa.String(200), nullable=False),
        sa.Column("timezone", sa.String(64), server_default="Asia/Kolkata", nullable=False),
        sa.Column("is_active", sa.Boolean(), server_default=sa.true(), nullable=False),
        sa.ForeignKeyConstraint(["legal_entity_id"], ["legal_entities.id"]),
        sa.PrimaryKeyConstraint("id"),
        sa.UniqueConstraint("code"),
    )
    op.create_index("ix_stores_legal_entity_id", "stores", ["legal_entity_id"])
    op.create_table(
        "service_areas",
        sa.Column("id", sa.Uuid(), nullable=False),
        sa.Column("code", sa.String(32), nullable=False),
        sa.Column("name", sa.String(200), nullable=False),
        sa.Column("is_active", sa.Boolean(), server_default=sa.true(), nullable=False),
        sa.PrimaryKeyConstraint("id"),
        sa.UniqueConstraint("code"),
    )
    op.create_table(
        "service_area_postal_codes",
        sa.Column("service_area_id", sa.Uuid(), nullable=False),
        sa.Column("postal_code", sa.String(6), nullable=False),
        sa.CheckConstraint("postal_code ~ '^[1-9][0-9]{5}$'", name="ck_service_area_postal_code"),
        sa.ForeignKeyConstraint(["service_area_id"], ["service_areas.id"]),
        sa.PrimaryKeyConstraint("service_area_id", "postal_code"),
    )
    op.create_index(
        "ix_service_area_postal_codes_lookup",
        "service_area_postal_codes",
        ["postal_code", "service_area_id"],
    )
    op.create_table(
        "store_service_areas",
        sa.Column("store_id", sa.Uuid(), nullable=False),
        sa.Column("service_area_id", sa.Uuid(), nullable=False),
        sa.Column("priority", sa.Integer(), server_default="0", nullable=False),
        sa.Column("is_active", sa.Boolean(), server_default=sa.true(), nullable=False),
        sa.CheckConstraint("priority >= 0", name="ck_store_service_area_priority"),
        sa.ForeignKeyConstraint(["service_area_id"], ["service_areas.id"]),
        sa.ForeignKeyConstraint(["store_id"], ["stores.id"]),
        sa.PrimaryKeyConstraint("store_id", "service_area_id"),
    )
    op.create_index(
        "ix_store_service_areas_service_area_id", "store_service_areas", ["service_area_id"]
    )


def downgrade() -> None:
    op.drop_table("store_service_areas")
    op.drop_table("service_area_postal_codes")
    op.drop_table("service_areas")
    op.drop_table("stores")
    op.drop_table("legal_entities")
