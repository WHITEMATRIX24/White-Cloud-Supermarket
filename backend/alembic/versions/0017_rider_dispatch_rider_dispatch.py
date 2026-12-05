"""Add rider assignment, delivery attempts, bag scans and immutable dispatch custody."""

from collections.abc import Sequence

import sqlalchemy as sa

from alembic import op

revision: str = "0017_rider_dispatch"
down_revision: str | None = "0016_fulfilment_picking"
branch_labels: str | Sequence[str] | None = None
depends_on: str | Sequence[str] | None = None


def upgrade() -> None:
    op.create_table(
        "delivery_tasks",
        sa.Column("id", sa.Uuid(), nullable=False),
        sa.Column("order_id", sa.Uuid(), nullable=False),
        sa.Column("store_id", sa.Uuid(), nullable=False),
        sa.Column("rider_id", sa.Uuid(), nullable=True),
        sa.Column("state", sa.String(length=20), server_default="QUEUED", nullable=False),
        sa.Column(
            "created_at",
            sa.DateTime(timezone=True),
            server_default=sa.text("now()"),
            nullable=False,
        ),
        sa.CheckConstraint(
            "state IN ('QUEUED','ASSIGNED','ACCEPTED','OUT_FOR_DELIVERY','DELIVERY_FAILED',"
            "'DELIVERED','CLOSED')",
            name="ck_delivery_task_state",
        ),
        sa.ForeignKeyConstraint(
            ["order_id", "store_id"],
            ["orders.id", "orders.store_id"],
        ),
        sa.ForeignKeyConstraint(
            ["rider_id"],
            ["users.id"],
        ),
        sa.PrimaryKeyConstraint("id"),
        sa.UniqueConstraint("order_id"),
    )
    op.create_index(
        "ix_delivery_task_store_state", "delivery_tasks", ["store_id", "state", "id"], unique=False
    )
    op.create_table(
        "delivery_attempts",
        sa.Column("id", sa.Uuid(), nullable=False),
        sa.Column("task_id", sa.Uuid(), nullable=False),
        sa.Column("rider_id", sa.Uuid(), nullable=False),
        sa.Column("number", sa.Integer(), nullable=False),
        sa.Column("state", sa.String(length=20), server_default="ACCEPTED", nullable=False),
        sa.Column(
            "created_at",
            sa.DateTime(timezone=True),
            server_default=sa.text("now()"),
            nullable=False,
        ),
        sa.Column("dispatched_at", sa.DateTime(timezone=True), nullable=True),
        sa.Column("completed_at", sa.DateTime(timezone=True), nullable=True),
        sa.Column("failure_reason", sa.String(length=32), nullable=True),
        sa.CheckConstraint(
            "number > 0 AND state IN ('ACCEPTED','OUT_FOR_DELIVERY','DELIVERED',"
            "'FAILED','CANCELLED')",
            name="ck_delivery_attempt_state",
        ),
        sa.ForeignKeyConstraint(
            ["rider_id"],
            ["users.id"],
        ),
        sa.ForeignKeyConstraint(
            ["task_id"],
            ["delivery_tasks.id"],
        ),
        sa.PrimaryKeyConstraint("id"),
        sa.UniqueConstraint("task_id", "number", name="uq_delivery_attempt_number"),
    )
    op.create_index(
        "uq_delivery_attempt_active",
        "delivery_attempts",
        ["task_id"],
        unique=True,
        postgresql_where=sa.text("state IN ('ACCEPTED','OUT_FOR_DELIVERY')"),
    )
    op.create_table(
        "rider_assignment_events",
        sa.Column("id", sa.Uuid(), nullable=False),
        sa.Column("task_id", sa.Uuid(), nullable=False),
        sa.Column("rider_id", sa.Uuid(), nullable=False),
        sa.Column("actor_id", sa.Uuid(), nullable=False),
        sa.Column("request_id", sa.Uuid(), nullable=False),
        sa.Column("action", sa.String(length=16), nullable=False),
        sa.Column(
            "created_at",
            sa.DateTime(timezone=True),
            server_default=sa.text("now()"),
            nullable=False,
        ),
        sa.ForeignKeyConstraint(
            ["actor_id"],
            ["users.id"],
        ),
        sa.ForeignKeyConstraint(
            ["rider_id"],
            ["users.id"],
        ),
        sa.ForeignKeyConstraint(
            ["task_id"],
            ["delivery_tasks.id"],
        ),
        sa.PrimaryKeyConstraint("id"),
        sa.UniqueConstraint("task_id", "request_id", "action", name="uq_rider_assignment_request"),
    )
    op.create_index(
        "ix_rider_assignment_task", "rider_assignment_events", ["task_id"], unique=False
    )
    op.create_table(
        "dispatch_bag_scans",
        sa.Column("attempt_id", sa.Uuid(), nullable=False),
        sa.Column("bag_id", sa.Uuid(), nullable=False),
        sa.Column("request_id", sa.Uuid(), nullable=False),
        sa.Column(
            "scanned_at",
            sa.DateTime(timezone=True),
            server_default=sa.text("now()"),
            nullable=False,
        ),
        sa.ForeignKeyConstraint(
            ["attempt_id"],
            ["delivery_attempts.id"],
        ),
        sa.ForeignKeyConstraint(
            ["bag_id"],
            ["order_bags.id"],
        ),
        sa.PrimaryKeyConstraint("attempt_id", "bag_id"),
    )
    op.create_table(
        "dispatch_lines",
        sa.Column("pick_scan_id", sa.Uuid(), nullable=False),
        sa.Column("attempt_id", sa.Uuid(), nullable=False),
        sa.Column("movement_id", sa.Uuid(), nullable=False),
        sa.Column("quantity", sa.Integer(), nullable=False),
        sa.Column(
            "created_at",
            sa.DateTime(timezone=True),
            server_default=sa.text("now()"),
            nullable=False,
        ),
        sa.CheckConstraint("quantity > 0", name="ck_dispatch_line_quantity"),
        sa.ForeignKeyConstraint(
            ["attempt_id"],
            ["delivery_attempts.id"],
        ),
        sa.ForeignKeyConstraint(
            ["movement_id"],
            ["stock_movements.id"],
        ),
        sa.ForeignKeyConstraint(
            ["pick_scan_id"],
            ["pick_scans.id"],
        ),
        sa.PrimaryKeyConstraint("pick_scan_id"),
        sa.UniqueConstraint("movement_id"),
    )
    op.create_index(
        op.f("ix_dispatch_lines_attempt_id"), "dispatch_lines", ["attempt_id"], unique=False
    )
    op.execute("""
        INSERT INTO delivery_tasks (id, order_id, store_id)
        SELECT gen_random_uuid(), id, store_id FROM orders WHERE status = 'PACKED'
    """)
    for table in ("rider_assignment_events", "dispatch_bag_scans", "dispatch_lines"):
        op.execute(f"""
            CREATE TRIGGER dispatch_append_only BEFORE UPDATE OR DELETE OR TRUNCATE ON {table}
            FOR EACH STATEMENT EXECUTE FUNCTION reject_stock_movement_changes()
        """)
    for table, columns in (
        ("delivery_tasks", "'rider_id','state'"),
        ("delivery_attempts", "'state','dispatched_at','completed_at','failure_reason'"),
    ):
        op.execute(f"""
            CREATE TRIGGER delivery_immutable BEFORE UPDATE OR DELETE ON {table}
            FOR EACH ROW EXECUTE FUNCTION protect_commerce_snapshot({columns})
        """)
        op.execute(f"""
            CREATE TRIGGER delivery_no_truncate BEFORE TRUNCATE ON {table}
            FOR EACH STATEMENT EXECUTE FUNCTION reject_stock_movement_changes()
        """)


def downgrade() -> None:
    op.execute("""
        DO $$
        BEGIN
            IF EXISTS (SELECT 1 FROM rider_assignment_events)
                OR EXISTS (SELECT 1 FROM delivery_attempts)
            THEN
                RAISE EXCEPTION 'Delivery downgrade would remove assignment or dispatch history';
            END IF;
        END;
        $$;
    """)
    op.drop_index(op.f("ix_dispatch_lines_attempt_id"), table_name="dispatch_lines")
    op.drop_table("dispatch_lines")
    op.drop_table("dispatch_bag_scans")
    op.drop_index("ix_rider_assignment_task", table_name="rider_assignment_events")
    op.drop_table("rider_assignment_events")
    op.drop_index(
        "uq_delivery_attempt_active",
        table_name="delivery_attempts",
        postgresql_where=sa.text("state IN ('ACCEPTED','OUT_FOR_DELIVERY')"),
    )
    op.drop_table("delivery_attempts")
    op.drop_index("ix_delivery_task_store_state", table_name="delivery_tasks")
    op.drop_table("delivery_tasks")
