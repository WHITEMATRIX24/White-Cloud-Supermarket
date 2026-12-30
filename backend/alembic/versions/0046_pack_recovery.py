"""Keep recovered assembly contents in dedicated, non-sellable custody."""

import sqlalchemy as sa
from sqlalchemy.dialects.postgresql import JSONB

from alembic import op

revision = "0046_pack_recovery"
down_revision = "0045_home_banners"
branch_labels = None
depends_on = None


def _causes(include_recovery):
    causes = (
        "RECEIVING",
        "AUTHENTICITY_HOLD",
        "EXPIRY",
        "SHORT_SHELF_LIFE",
        "MISSING_EXPIRY",
        "DAMAGE",
        "RECALL",
        "RETURNED",
        "OTHER",
        "UNCLASSIFIED",
    )
    if include_recovery:
        causes += ("RECOVERY",)
    for table, column, constraint, values in (
        ("lots", "blocked_cause", "ck_lots_blocked_cause", causes + ("NONE", "MIXED")),
        ("blocked_custody", "cause", "ck_blocked_custody_cause", causes),
    ):
        op.drop_constraint(constraint, table, type_="check")
        op.create_check_constraint(constraint, table, f"{column} IN {values}")


def upgrade():
    op.add_column("inventory_requests", sa.Column("recovery", JSONB()))
    op.create_check_constraint(
        "ck_inventory_recovery",
        "inventory_requests",
        "recovery IS NULL OR (kind='DISPOSAL' AND cause='EXPIRY' "
        "AND jsonb_typeof(recovery)='array')",
    )
    _causes(True)


def downgrade():
    if op.get_bind().scalar(
        sa.text("SELECT EXISTS(SELECT 1 FROM inventory_requests WHERE recovery IS NOT NULL)")
    ):
        raise RuntimeError("Preserve recorded dismantling history")
    _causes(False)
    op.drop_constraint("ck_inventory_recovery", "inventory_requests", type_="check")
    op.drop_column("inventory_requests", "recovery")
