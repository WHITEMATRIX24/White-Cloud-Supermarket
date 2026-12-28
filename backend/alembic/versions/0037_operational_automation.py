"""Allow explicit system attribution for automated assignment and invoices."""

import sqlalchemy as sa

from alembic import op

revision = "0037_operational_automation"
down_revision = "0036_push_notifications"
branch_labels = None
depends_on = None


def upgrade():
    op.alter_column("rider_assignment_events", "actor_id", existing_type=sa.Uuid(), nullable=True)
    op.alter_column("invoices", "issued_by", existing_type=sa.Uuid(), nullable=True)


def downgrade():
    bind = op.get_bind()
    for table, column in (("rider_assignment_events", "actor_id"), ("invoices", "issued_by")):
        if bind.execute(sa.text(f"SELECT 1 FROM {table} WHERE {column} IS NULL LIMIT 1")).first():
            raise RuntimeError("Cannot downgrade while system-attributed records exist")
    op.alter_column("invoices", "issued_by", existing_type=sa.Uuid(), nullable=False)
    op.alter_column("rider_assignment_events", "actor_id", existing_type=sa.Uuid(), nullable=False)
