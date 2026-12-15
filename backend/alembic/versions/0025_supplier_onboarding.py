"""Store-scoped supplier registration requests."""

import sqlalchemy as sa

from alembic import op

revision = "0025_supplier_onboarding"
down_revision = "0024_receiver_withdrawal"
branch_labels = None
depends_on = None


def upgrade():
    op.create_table(
        "supplier_requests",
        sa.Column("id", sa.Uuid(), primary_key=True),
        sa.Column("store_id", sa.Uuid(), sa.ForeignKey("stores.id"), nullable=False),
        sa.Column("requested_by", sa.Uuid(), sa.ForeignKey("users.id"), nullable=False),
        sa.Column("name", sa.String(200), nullable=False),
        sa.Column("normalized_name", sa.String(200), nullable=False),
        sa.Column("phone", sa.String(40), nullable=False),
        sa.Column("gstin", sa.String(15)),
        sa.Column("address", sa.String(500), nullable=False),
        sa.Column(
            "invoice_evidence_id", sa.Uuid(), sa.ForeignKey("evidence_objects.id"), nullable=False
        ),
        sa.Column("status", sa.String(12), nullable=False, server_default="PENDING"),
        sa.Column("supplier_id", sa.Uuid(), sa.ForeignKey("suppliers.id")),
        sa.Column("decided_by", sa.Uuid(), sa.ForeignKey("users.id")),
        sa.Column("decision_reason", sa.String(500)),
        sa.Column("decided_at", sa.DateTime(timezone=True)),
        sa.Column(
            "created_at", sa.DateTime(timezone=True), nullable=False, server_default=sa.func.now()
        ),
        sa.CheckConstraint(
            "status IN ('PENDING','APPROVED','REJECTED')", name="ck_supplier_request_status"
        ),
        sa.CheckConstraint(
            "(status = 'PENDING' AND decided_by IS NULL AND decided_at IS NULL "
            "AND supplier_id IS NULL)"
            " OR (status = 'APPROVED' AND decided_by IS NOT NULL AND decided_at IS NOT NULL "
            "AND supplier_id IS NOT NULL)"
            " OR (status = 'REJECTED' AND decided_by IS NOT NULL AND decided_at IS NOT NULL "
            "AND supplier_id IS NULL)",
            name="ck_supplier_request_decision",
        ),
    )
    op.create_index(
        "ix_supplier_requests_store_status",
        "supplier_requests",
        ["store_id", "status", "created_at"],
    )


def downgrade():
    raise RuntimeError("Supplier request history must be preserved")
