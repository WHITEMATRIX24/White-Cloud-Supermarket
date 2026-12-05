"""Add short-pick review, physical unpick and immutable order adjustments."""

from collections.abc import Sequence

import sqlalchemy as sa

from alembic import op

revision: str = "0020_fulfilment_resolution"
down_revision: str | None = "0019_returns_and_cash"
branch_labels: str | Sequence[str] | None = None
depends_on: str | Sequence[str] | None = None


def upgrade() -> None:
    op.create_table(
        "order_fulfilment_adjustments",
        sa.Column("id", sa.Uuid(), nullable=False),
        sa.Column("order_id", sa.Uuid(), nullable=False),
        sa.Column("order_item_id", sa.Uuid(), nullable=True),
        sa.Column("quantity", sa.Integer(), nullable=False),
        sa.Column("amount_paise", sa.BigInteger(), nullable=False),
        sa.Column("reason", sa.String(length=24), nullable=False),
        sa.Column("request_id", sa.Uuid(), nullable=False),
        sa.Column("actor_id", sa.Uuid(), nullable=False),
        sa.Column(
            "created_at",
            sa.DateTime(timezone=True),
            server_default=sa.text("now()"),
            nullable=False,
        ),
        sa.CheckConstraint("amount_paise >= 0", name="ck_fulfilment_adjustment_amount"),
        sa.ForeignKeyConstraint(
            ["actor_id"],
            ["users.id"],
        ),
        sa.ForeignKeyConstraint(
            ["order_id"],
            ["orders.id"],
        ),
        sa.ForeignKeyConstraint(
            ["order_item_id"],
            ["order_items.id"],
        ),
        sa.PrimaryKeyConstraint("id"),
        sa.UniqueConstraint("order_id", "request_id", name="uq_fulfilment_adjustment_request"),
    )
    op.create_table(
        "short_pick_reports",
        sa.Column("id", sa.Uuid(), nullable=False),
        sa.Column("task_id", sa.Uuid(), nullable=False),
        sa.Column("allocation_id", sa.Uuid(), nullable=False),
        sa.Column("reported_by", sa.Uuid(), nullable=False),
        sa.Column("scan_ref", sa.Uuid(), nullable=False),
        sa.Column("reason", sa.String(length=24), nullable=False),
        sa.Column("missing", sa.Integer(), nullable=False),
        sa.Column("still_unallocated", sa.Integer(), nullable=False),
        sa.Column("state", sa.String(length=16), nullable=False),
        sa.Column("decided_by", sa.Uuid(), nullable=True),
        sa.Column("decided_at", sa.DateTime(timezone=True), nullable=True),
        sa.CheckConstraint(
            "missing > 0 AND still_unallocated BETWEEN 0 AND missing"
            " AND state IN ('UNRESOLVED','REALLOCATED','CANCELLED')",
            name="ck_short_pick_quantity_state",
        ),
        sa.ForeignKeyConstraint(
            ["allocation_id"],
            ["reservation_allocations.id"],
        ),
        sa.ForeignKeyConstraint(
            ["decided_by"],
            ["users.id"],
        ),
        sa.ForeignKeyConstraint(
            ["reported_by"],
            ["users.id"],
        ),
        sa.ForeignKeyConstraint(
            ["task_id"],
            ["pick_tasks.id"],
        ),
        sa.PrimaryKeyConstraint("id"),
        sa.UniqueConstraint("task_id", "scan_ref", name="uq_short_pick_reference"),
    )
    op.create_index(
        op.f("ix_short_pick_reports_task_id"), "short_pick_reports", ["task_id"], unique=False
    )
    op.create_table(
        "unpick_tasks",
        sa.Column("id", sa.Uuid(), nullable=False),
        sa.Column("pick_task_id", sa.Uuid(), nullable=False),
        sa.Column("scan_id", sa.Uuid(), nullable=False),
        sa.Column("quantity", sa.Integer(), nullable=False),
        sa.Column("reason", sa.String(length=16), nullable=False),
        sa.Column("movement_id", sa.Uuid(), nullable=True),
        sa.Column("finished_by", sa.Uuid(), nullable=True),
        sa.Column("finished_at", sa.DateTime(timezone=True), nullable=True),
        sa.CheckConstraint("reason IN ('CANCELLATION','SAFETY_HOLD')", name="ck_unpick_reason"),
        sa.CheckConstraint("quantity > 0", name="ck_unpick_quantity"),
        sa.ForeignKeyConstraint(
            ["finished_by"],
            ["users.id"],
        ),
        sa.ForeignKeyConstraint(
            ["movement_id"],
            ["stock_movements.id"],
        ),
        sa.ForeignKeyConstraint(
            ["pick_task_id"],
            ["pick_tasks.id"],
        ),
        sa.ForeignKeyConstraint(
            ["scan_id"],
            ["pick_scans.id"],
        ),
        sa.PrimaryKeyConstraint("id"),
        sa.UniqueConstraint("movement_id"),
        sa.UniqueConstraint("scan_id"),
    )
    op.create_index(
        op.f("ix_unpick_tasks_pick_task_id"), "unpick_tasks", ["pick_task_id"], unique=False
    )
    op.execute("""
        CREATE TRIGGER fulfilment_adjustment_append_only
        BEFORE UPDATE OR DELETE OR TRUNCATE ON order_fulfilment_adjustments
        FOR EACH STATEMENT EXECUTE FUNCTION reject_stock_movement_changes()
    """)
    for table, allowed in (
        ("short_pick_reports", "'state','decided_by','decided_at'"),
        ("unpick_tasks", "'movement_id','finished_by','finished_at'"),
    ):
        op.execute(f"""
            CREATE TRIGGER fulfilment_resolution_immutable BEFORE UPDATE OR DELETE ON {table}
            FOR EACH ROW EXECUTE FUNCTION protect_commerce_snapshot({allowed})
        """)
        op.execute(f"""
            CREATE TRIGGER fulfilment_resolution_no_truncate BEFORE TRUNCATE ON {table}
            FOR EACH STATEMENT EXECUTE FUNCTION reject_stock_movement_changes()
        """)


def downgrade() -> None:
    op.execute("""
        DO $$
        BEGIN
            IF EXISTS (SELECT 1 FROM short_pick_reports)
                OR EXISTS (SELECT 1 FROM unpick_tasks)
                OR EXISTS (SELECT 1 FROM order_fulfilment_adjustments)
            THEN
                RAISE EXCEPTION 'Fulfilment downgrade would remove resolution history';
            END IF;
        END;
        $$;
    """)
    op.drop_index(op.f("ix_unpick_tasks_pick_task_id"), table_name="unpick_tasks")
    op.drop_table("unpick_tasks")
    op.drop_index(op.f("ix_short_pick_reports_task_id"), table_name="short_pick_reports")
    op.drop_table("short_pick_reports")
    op.drop_table("order_fulfilment_adjustments")
