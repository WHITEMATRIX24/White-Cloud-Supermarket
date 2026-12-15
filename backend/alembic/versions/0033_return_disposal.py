"""Permit linked return disposal through existing independent stock approval."""

from alembic import op

revision = "0033_return_disposal"
down_revision = "0032_return_completion"
branch_labels = None
depends_on = None


def upgrade():
    op.drop_constraint("ck_inventory_request_kind", "inventory_requests", type_="check")
    op.create_check_constraint(
        "ck_inventory_request_kind",
        "inventory_requests",
        "(kind = 'ADJUSTMENT' AND count_line_id IS NOT NULL AND cause IS NULL)"
        " OR (kind = 'DISPOSAL' AND count_line_id IS NULL AND cause IS NOT NULL"
        " AND cause IN ('DAMAGE','EXPIRY','SHORT_SHELF_LIFE','RETURNED'))",
    )


def downgrade():
    op.drop_constraint("ck_inventory_request_kind", "inventory_requests", type_="check")
    op.create_check_constraint(
        "ck_inventory_request_kind",
        "inventory_requests",
        "(kind = 'ADJUSTMENT' AND count_line_id IS NOT NULL AND cause IS NULL)"
        " OR (kind = 'DISPOSAL' AND count_line_id IS NULL AND cause IS NOT NULL"
        " AND cause IN ('DAMAGE','EXPIRY','SHORT_SHELF_LIFE'))",
    )
