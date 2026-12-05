"""Add firm-reservation picking, pick custody, bagging and scan history."""

from collections.abc import Sequence

import sqlalchemy as sa

from alembic import op

revision: str = "0016_fulfilment_picking"
down_revision: str | None = "0015_payment_accounting"
branch_labels: str | Sequence[str] | None = None
depends_on: str | Sequence[str] | None = None


def upgrade() -> None:
    op.create_table(
        "pick_tasks",
        sa.Column("id", sa.Uuid(), nullable=False),
        sa.Column("order_id", sa.Uuid(), nullable=False),
        sa.Column("store_id", sa.Uuid(), nullable=False),
        sa.Column("picker_id", sa.Uuid(), nullable=True),
        sa.Column("state", sa.String(length=12), server_default="QUEUED", nullable=False),
        sa.Column(
            "created_at",
            sa.DateTime(timezone=True),
            server_default=sa.text("now()"),
            nullable=False,
        ),
        sa.CheckConstraint(
            "state IN ('QUEUED','ASSIGNED','PICKING','PACKED','CANCELLED')",
            name="ck_pick_task_state",
        ),
        sa.ForeignKeyConstraint(
            ["order_id", "store_id"],
            ["orders.id", "orders.store_id"],
        ),
        sa.ForeignKeyConstraint(
            ["picker_id"],
            ["users.id"],
        ),
        sa.PrimaryKeyConstraint("id"),
        sa.UniqueConstraint("order_id"),
    )
    op.create_index(
        "ix_pick_task_store_state", "pick_tasks", ["store_id", "state", "id"], unique=False
    )
    op.create_table(
        "order_bags",
        sa.Column("id", sa.Uuid(), nullable=False),
        sa.Column("task_id", sa.Uuid(), nullable=False),
        sa.Column("label_code", sa.String(length=48), nullable=False),
        sa.Column("state", sa.String(length=12), server_default="OPEN", nullable=False),
        sa.Column(
            "created_at",
            sa.DateTime(timezone=True),
            server_default=sa.text("now()"),
            nullable=False,
        ),
        sa.CheckConstraint(
            "state IN ('OPEN','SEALED','VOIDED','DISPATCHED')", name="ck_order_bag_state"
        ),
        sa.ForeignKeyConstraint(
            ["task_id"],
            ["pick_tasks.id"],
        ),
        sa.PrimaryKeyConstraint("id"),
        sa.UniqueConstraint("label_code"),
    )
    op.create_index(op.f("ix_order_bags_task_id"), "order_bags", ["task_id"], unique=False)
    op.create_table(
        "order_bag_events",
        sa.Column("id", sa.Uuid(), nullable=False),
        sa.Column("bag_id", sa.Uuid(), nullable=False),
        sa.Column("actor_id", sa.Uuid(), nullable=False),
        sa.Column("request_id", sa.Uuid(), nullable=False),
        sa.Column("action", sa.String(length=24), nullable=False),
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
            ["bag_id"],
            ["order_bags.id"],
        ),
        sa.PrimaryKeyConstraint("id"),
        sa.UniqueConstraint("bag_id", "request_id", "action", name="uq_order_bag_event_request"),
    )
    op.create_index("ix_order_bag_event_bag", "order_bag_events", ["bag_id"], unique=False)
    op.create_table(
        "pick_task_items",
        sa.Column("id", sa.Uuid(), nullable=False),
        sa.Column("task_id", sa.Uuid(), nullable=False),
        sa.Column("order_item_id", sa.Uuid(), nullable=False),
        sa.Column("quantity", sa.Integer(), nullable=False),
        sa.CheckConstraint("quantity > 0", name="ck_pick_task_item_quantity"),
        sa.ForeignKeyConstraint(
            ["order_item_id"],
            ["order_items.id"],
        ),
        sa.ForeignKeyConstraint(
            ["task_id"],
            ["pick_tasks.id"],
        ),
        sa.PrimaryKeyConstraint("id"),
        sa.UniqueConstraint("task_id", "order_item_id", name="uq_pick_task_order_item"),
    )
    op.create_table(
        "pick_scans",
        sa.Column("id", sa.Uuid(), nullable=False),
        sa.Column("task_id", sa.Uuid(), nullable=False),
        sa.Column("task_item_id", sa.Uuid(), nullable=False),
        sa.Column("allocation_id", sa.Uuid(), nullable=False),
        sa.Column("movement_id", sa.Uuid(), nullable=False),
        sa.Column("picker_id", sa.Uuid(), nullable=False),
        sa.Column("scan_ref", sa.Uuid(), nullable=False),
        sa.Column("quantity", sa.Integer(), nullable=False),
        sa.Column("unpicked", sa.Integer(), server_default="0", nullable=False),
        sa.Column("dispatched", sa.Integer(), server_default="0", nullable=False),
        sa.Column(
            "created_at",
            sa.DateTime(timezone=True),
            server_default=sa.text("now()"),
            nullable=False,
        ),
        sa.CheckConstraint(
            "quantity > 0 AND unpicked >= 0 AND dispatched >= 0"
            " AND unpicked + dispatched <= quantity",
            name="ck_pick_scan_custody",
        ),
        sa.ForeignKeyConstraint(
            ["allocation_id"],
            ["reservation_allocations.id"],
        ),
        sa.ForeignKeyConstraint(
            ["movement_id"],
            ["stock_movements.id"],
        ),
        sa.ForeignKeyConstraint(
            ["picker_id"],
            ["users.id"],
        ),
        sa.ForeignKeyConstraint(
            ["task_id"],
            ["pick_tasks.id"],
        ),
        sa.ForeignKeyConstraint(
            ["task_item_id"],
            ["pick_task_items.id"],
        ),
        sa.PrimaryKeyConstraint("id"),
        sa.UniqueConstraint("movement_id"),
        sa.UniqueConstraint("task_id", "scan_ref", name="uq_pick_scan_reference"),
    )
    op.create_index("ix_pick_scan_allocation", "pick_scans", ["allocation_id"], unique=False)
    op.create_table(
        "order_bag_items",
        sa.Column("bag_id", sa.Uuid(), nullable=False),
        sa.Column("pick_scan_id", sa.Uuid(), nullable=False),
        sa.Column("quantity", sa.Integer(), nullable=False),
        sa.CheckConstraint("quantity > 0", name="ck_order_bag_item_quantity"),
        sa.ForeignKeyConstraint(
            ["bag_id"],
            ["order_bags.id"],
        ),
        sa.ForeignKeyConstraint(
            ["pick_scan_id"],
            ["pick_scans.id"],
        ),
        sa.PrimaryKeyConstraint("bag_id", "pick_scan_id"),
    )
    op.execute("""
        INSERT INTO pick_tasks (id, order_id, store_id)
        SELECT gen_random_uuid(), id, store_id FROM orders WHERE status = 'CONFIRMED'
    """)
    op.execute("""
        INSERT INTO pick_task_items (id, task_id, order_item_id, quantity)
        SELECT gen_random_uuid(), t.id, i.id, i.quantity
        FROM pick_tasks t JOIN order_items i ON i.order_id = t.order_id
    """)
    for table in ("pick_task_items", "order_bag_events"):
        op.execute(f"""
            CREATE TRIGGER fulfilment_append_only BEFORE UPDATE OR DELETE OR TRUNCATE ON {table}
            FOR EACH STATEMENT EXECUTE FUNCTION reject_stock_movement_changes()
        """)
    for table, columns in (
        ("pick_tasks", "'picker_id','state'"),
        ("pick_scans", "'unpicked','dispatched'"),
        ("order_bags", "'state'"),
        ("order_bag_items", "'quantity'"),
    ):
        op.execute(f"""
            CREATE TRIGGER fulfilment_immutable BEFORE UPDATE OR DELETE ON {table}
            FOR EACH ROW EXECUTE FUNCTION protect_commerce_snapshot({columns})
        """)
        op.execute(f"""
            CREATE TRIGGER fulfilment_no_truncate BEFORE TRUNCATE ON {table}
            FOR EACH STATEMENT EXECUTE FUNCTION reject_stock_movement_changes()
        """)
    op.execute("""
        CREATE FUNCTION validate_pick_scan_scope() RETURNS trigger LANGUAGE plpgsql AS $$
        BEGIN
            IF TG_OP = 'UPDATE' AND (NEW.unpicked < OLD.unpicked OR NEW.dispatched < OLD.dispatched)
            THEN
                RAISE EXCEPTION 'Pick movement history cannot decrease' USING ERRCODE = '55000';
            END IF;
            IF NOT EXISTS (
                SELECT 1 FROM pick_task_items i
                JOIN pick_tasks t ON t.id = i.task_id
                JOIN reservation_allocations a ON a.id = NEW.allocation_id
                JOIN reservation_lines l ON l.id = a.line_id
                WHERE i.id = NEW.task_item_id AND t.id = NEW.task_id
                  AND l.order_item_id = i.order_item_id AND l.order_id = t.order_id
            ) THEN
                RAISE EXCEPTION 'Pick custody scope mismatch' USING ERRCODE = '23514';
            END IF;
            RETURN NEW;
        END;
        $$;
    """)
    op.execute("""
        CREATE TRIGGER pick_scan_scope BEFORE INSERT OR UPDATE ON pick_scans
        FOR EACH ROW EXECUTE FUNCTION validate_pick_scan_scope();
    """)


def downgrade() -> None:
    op.execute("""
        DO $$
        BEGIN
            IF EXISTS (SELECT 1 FROM pick_scans) OR EXISTS (SELECT 1 FROM order_bags)
                OR EXISTS (SELECT 1 FROM pick_tasks WHERE state <> 'QUEUED')
            THEN
                RAISE EXCEPTION 'Fulfilment downgrade would remove picking and packing history';
            END IF;
        END;
        $$;
    """)
    op.drop_table("order_bag_items")
    op.drop_index("ix_pick_scan_allocation", table_name="pick_scans")
    op.drop_table("pick_scans")
    op.execute("DROP FUNCTION validate_pick_scan_scope()")
    op.drop_table("pick_task_items")
    op.drop_index("ix_order_bag_event_bag", table_name="order_bag_events")
    op.drop_table("order_bag_events")
    op.drop_index(op.f("ix_order_bags_task_id"), table_name="order_bags")
    op.drop_table("order_bags")
    op.drop_index("ix_pick_task_store_state", table_name="pick_tasks")
    op.drop_table("pick_tasks")
