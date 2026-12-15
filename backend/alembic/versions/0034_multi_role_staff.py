"""Allow distinct operational roles per employee and store."""

import sqlalchemy as sa

from alembic import op

revision = "0034_multi_role_staff"
down_revision = "0033_return_disposal"
branch_labels = None
depends_on = None


def upgrade():
    op.create_index(
        "uq_user_roles_active_store_role",
        "user_roles",
        ["user_id", "store_id", "role_code"],
        unique=True,
        postgresql_where=sa.text("revoked_at IS NULL AND store_id IS NOT NULL"),
    )
    op.drop_index("uq_user_roles_active_store", table_name="user_roles")


def downgrade():
    # Fail safely if active multi-role assignments exist; never discard grants.
    op.create_index(
        "uq_user_roles_active_store",
        "user_roles",
        ["user_id", "store_id"],
        unique=True,
        postgresql_where=sa.text("revoked_at IS NULL AND store_id IS NOT NULL"),
    )
    op.drop_index("uq_user_roles_active_store_role", table_name="user_roles")
