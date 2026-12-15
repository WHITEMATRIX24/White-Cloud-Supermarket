"""Link damage observations to independently reviewed disposals."""

import sqlalchemy as sa

from alembic import op

revision = "0035_damage_disposal"
down_revision = "0034_multi_role_staff"
branch_labels = None
depends_on = None


def upgrade():
    op.add_column(
        "inventory_requests", sa.Column("damage_observation_id", sa.Uuid(), nullable=True)
    )
    op.create_foreign_key(
        "fk_inventory_request_damage",
        "inventory_requests",
        "inventory_damage_observations",
        ["damage_observation_id"],
        ["id"],
    )
    op.create_check_constraint(
        "ck_inventory_request_damage_link",
        "inventory_requests",
        "damage_observation_id IS NULL OR (kind = 'DISPOSAL' AND cause = 'DAMAGE')",
    )
    op.create_index(
        "uq_inventory_request_active_damage",
        "inventory_requests",
        ["damage_observation_id"],
        unique=True,
        postgresql_where=sa.text(
            "state IN ('PENDING','APPROVED') AND damage_observation_id IS NOT NULL"
        ),
    )


def downgrade():
    op.drop_index("uq_inventory_request_active_damage", table_name="inventory_requests")
    op.drop_constraint("ck_inventory_request_damage_link", "inventory_requests", type_="check")
    op.drop_constraint("fk_inventory_request_damage", "inventory_requests", type_="foreignkey")
    op.drop_column("inventory_requests", "damage_observation_id")
