"""Preserve submitted version references when a Receiver withdraws a draft."""

from alembic import op

revision = "0024_receiver_withdrawal"
down_revision = "0023_customer_profile_details"
branch_labels = None
depends_on = None

_BASE = (
    "(state = 'SUBMITTED' AND submitted_version_id IS NOT NULL"
    " AND submitted_sku_id IS NOT NULL AND submitted_at IS NOT NULL)"
    " OR (state <> 'SUBMITTED' AND submitted_version_id IS NULL"
    " AND submitted_sku_id IS NULL AND submitted_at IS NULL)"
)
_WITHDRAWN = (
    " OR (state = 'ABANDONED' AND submitted_version_id IS NOT NULL"
    " AND submitted_sku_id IS NOT NULL AND submitted_at IS NOT NULL)"
)


def upgrade() -> None:
    op.drop_constraint("ck_ingestion_submission", "ingestion_drafts", type_="check")
    op.create_check_constraint("ck_ingestion_submission", "ingestion_drafts", _BASE + _WITHDRAWN)


def downgrade() -> None:
    # Do not erase the historical linkage to make a downgrade succeed.
    op.drop_constraint("ck_ingestion_submission", "ingestion_drafts", type_="check")
    op.create_check_constraint("ck_ingestion_submission", "ingestion_drafts", _BASE)
