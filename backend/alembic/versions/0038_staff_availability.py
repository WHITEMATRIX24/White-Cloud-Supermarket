"""Explicit session-bound staff availability."""

import sqlalchemy as sa

from alembic import op

revision = "0038_staff_availability"
down_revision = "0037_operational_automation"
branch_labels = None
depends_on = None


def upgrade():
    op.create_table(
        "staff_availability",
        sa.Column("user_id", sa.Uuid(), sa.ForeignKey("users.id"), primary_key=True),
        sa.Column("store_id", sa.Uuid(), sa.ForeignKey("stores.id"), nullable=False),
        sa.Column("session_id", sa.Uuid(), sa.ForeignKey("auth_sessions.id"), nullable=False),
        sa.Column("role_code", sa.String(32), nullable=False),
        sa.Column("status", sa.String(12), nullable=False),
        sa.Column("expires_at", sa.DateTime(timezone=True), nullable=False),
        sa.CheckConstraint(
            "role_code IN ('PICKER_PACKER','RIDER')", name="ck_staff_availability_role"
        ),
        sa.CheckConstraint(
            "status IN ('AVAILABLE','ON_BREAK','OFFLINE')", name="ck_staff_availability_status"
        ),
    )
    op.create_index("ix_staff_availability_store", "staff_availability", ["store_id", "role_code"])


def downgrade():
    op.drop_table("staff_availability")
