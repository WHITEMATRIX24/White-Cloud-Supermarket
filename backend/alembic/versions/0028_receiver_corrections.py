"""Link product review decisions to editable receiving correction drafts."""

import sqlalchemy as sa

from alembic import op

revision = "0028_receiver_corrections"
down_revision = "0027_category_management"
branch_labels = None
depends_on = None


def upgrade():
    op.add_column("ingestion_drafts", sa.Column("correction_source_id", sa.Uuid()))
    op.add_column("ingestion_drafts", sa.Column("correction_decision_id", sa.Uuid()))
    op.add_column("ingestion_drafts", sa.Column("correction_reason", sa.String(500)))
    op.create_foreign_key(
        "fk_draft_correction_source",
        "ingestion_drafts",
        "ingestion_drafts",
        ["correction_source_id"],
        ["id"],
    )
    op.create_foreign_key(
        "fk_draft_correction_decision",
        "ingestion_drafts",
        "product_data_decisions",
        ["correction_decision_id"],
        ["id"],
    )
    op.create_unique_constraint(
        "uq_draft_correction_decision", "ingestion_drafts", ["correction_decision_id"]
    )
    op.create_index("ix_draft_correction_source", "ingestion_drafts", ["correction_source_id"])


def downgrade():
    raise RuntimeError("Correction history must be retained.")
