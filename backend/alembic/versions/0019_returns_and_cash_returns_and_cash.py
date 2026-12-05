"""Add blocked return receipts, disposition and reviewed rider cash settlements."""

from collections.abc import Sequence

import sqlalchemy as sa

from alembic import op

revision: str = "0019_returns_and_cash"
down_revision: str | None = "0018_delivery_proof"
branch_labels: str | Sequence[str] | None = None
depends_on: str | Sequence[str] | None = None


def upgrade() -> None:
    op.create_table(
        "rider_cash_settlements",
        sa.Column("id", sa.Uuid(), nullable=False),
        sa.Column("store_id", sa.Uuid(), nullable=False),
        sa.Column("rider_id", sa.Uuid(), nullable=False),
        sa.Column("received_by", sa.Uuid(), nullable=False),
        sa.Column("expected_paise", sa.BigInteger(), nullable=False),
        sa.Column("received_paise", sa.BigInteger(), nullable=False),
        sa.Column("state", sa.String(length=20), nullable=False),
        sa.Column("reviewed_by", sa.Uuid(), nullable=True),
        sa.Column("review_reason", sa.String(length=500), nullable=True),
        sa.Column("reviewed_at", sa.DateTime(timezone=True), nullable=True),
        sa.Column(
            "received_at",
            sa.DateTime(timezone=True),
            server_default=sa.text("now()"),
            nullable=False,
        ),
        sa.CheckConstraint(
            "expected_paise > 0 AND received_paise >= 0 AND"
            " state IN ('VERIFIED','VARIANCE','VARIANCE_RESOLVED')",
            name="ck_rider_cash_settlement_state",
        ),
        sa.ForeignKeyConstraint(
            ["received_by"],
            ["users.id"],
        ),
        sa.ForeignKeyConstraint(
            ["reviewed_by"],
            ["users.id"],
        ),
        sa.ForeignKeyConstraint(
            ["rider_id"],
            ["users.id"],
        ),
        sa.ForeignKeyConstraint(
            ["store_id"],
            ["stores.id"],
        ),
        sa.PrimaryKeyConstraint("id"),
    )
    op.create_index(
        op.f("ix_rider_cash_settlements_store_id"),
        "rider_cash_settlements",
        ["store_id"],
        unique=False,
    )
    op.create_table(
        "delivery_return_receipts",
        sa.Column("id", sa.Uuid(), nullable=False),
        sa.Column("task_id", sa.Uuid(), nullable=False),
        sa.Column("bag_id", sa.Uuid(), nullable=False),
        sa.Column("bin_id", sa.Uuid(), nullable=False),
        sa.Column("received_by", sa.Uuid(), nullable=False),
        sa.Column("request_id", sa.Uuid(), nullable=False),
        sa.Column(
            "received_at",
            sa.DateTime(timezone=True),
            server_default=sa.text("now()"),
            nullable=False,
        ),
        sa.ForeignKeyConstraint(
            ["bag_id"],
            ["order_bags.id"],
        ),
        sa.ForeignKeyConstraint(
            ["bin_id"],
            ["bins.id"],
        ),
        sa.ForeignKeyConstraint(
            ["received_by"],
            ["users.id"],
        ),
        sa.ForeignKeyConstraint(
            ["task_id"],
            ["delivery_tasks.id"],
        ),
        sa.PrimaryKeyConstraint("id"),
        sa.UniqueConstraint("bag_id"),
    )
    op.create_index(
        op.f("ix_delivery_return_receipts_task_id"),
        "delivery_return_receipts",
        ["task_id"],
        unique=False,
    )
    op.create_table(
        "rider_cash_settlement_items",
        sa.Column("order_id", sa.Uuid(), nullable=False),
        sa.Column("settlement_id", sa.Uuid(), nullable=False),
        sa.ForeignKeyConstraint(
            ["order_id"],
            ["delivery_door_payments.order_id"],
        ),
        sa.ForeignKeyConstraint(
            ["settlement_id"],
            ["rider_cash_settlements.id"],
        ),
        sa.PrimaryKeyConstraint("order_id"),
    )
    op.create_index(
        op.f("ix_rider_cash_settlement_items_settlement_id"),
        "rider_cash_settlement_items",
        ["settlement_id"],
        unique=False,
    )
    op.create_table(
        "delivery_return_receipt_items",
        sa.Column("receipt_id", sa.Uuid(), nullable=False),
        sa.Column("pick_scan_id", sa.Uuid(), nullable=False),
        sa.Column("expected", sa.Integer(), nullable=False),
        sa.Column("received", sa.Integer(), nullable=False),
        sa.Column("movement_id", sa.Uuid(), nullable=True),
        sa.CheckConstraint(
            "expected > 0 AND received BETWEEN 0 AND expected AND"
            " ((received = 0 AND movement_id IS NULL)"
            " OR (received > 0 AND movement_id IS NOT NULL))",
            name="ck_return_receipt_item_units",
        ),
        sa.ForeignKeyConstraint(
            ["movement_id"],
            ["stock_movements.id"],
        ),
        sa.ForeignKeyConstraint(
            ["pick_scan_id"],
            ["dispatch_lines.pick_scan_id"],
        ),
        sa.ForeignKeyConstraint(
            ["receipt_id"],
            ["delivery_return_receipts.id"],
        ),
        sa.PrimaryKeyConstraint("receipt_id", "pick_scan_id"),
        sa.UniqueConstraint("movement_id"),
    )
    op.create_table(
        "delivery_return_dispositions",
        sa.Column("receipt_id", sa.Uuid(), nullable=False),
        sa.Column("pick_scan_id", sa.Uuid(), nullable=False),
        sa.Column("actor_id", sa.Uuid(), nullable=False),
        sa.Column("decision", sa.String(length=24), nullable=False),
        sa.Column("request_id", sa.Uuid(), nullable=False),
        sa.Column("moved_id", sa.Uuid(), nullable=True),
        sa.Column(
            "decided_at",
            sa.DateTime(timezone=True),
            server_default=sa.text("now()"),
            nullable=False,
        ),
        sa.CheckConstraint(
            "decision IN ('KEEP_BLOCKED','SELLABLE','MISSING_REVIEWED')",
            name="ck_return_disposition_decision",
        ),
        sa.ForeignKeyConstraint(
            ["actor_id"],
            ["users.id"],
        ),
        sa.ForeignKeyConstraint(
            ["moved_id"],
            ["stock_movements.id"],
        ),
        sa.ForeignKeyConstraint(
            ["receipt_id", "pick_scan_id"],
            [
                "delivery_return_receipt_items.receipt_id",
                "delivery_return_receipt_items.pick_scan_id",
            ],
        ),
        sa.PrimaryKeyConstraint("receipt_id", "pick_scan_id"),
        sa.UniqueConstraint("moved_id"),
    )
    for table in (
        "delivery_return_receipts",
        "delivery_return_receipt_items",
        "delivery_return_dispositions",
        "rider_cash_settlement_items",
    ):
        op.execute(f"""
            CREATE TRIGGER delivery_accounting_append_only
            BEFORE UPDATE OR DELETE OR TRUNCATE ON {table}
            FOR EACH STATEMENT EXECUTE FUNCTION reject_stock_movement_changes()
        """)
    op.execute("""
        CREATE TRIGGER cash_settlement_immutable BEFORE UPDATE OR DELETE ON rider_cash_settlements
        FOR EACH ROW EXECUTE FUNCTION protect_commerce_snapshot(
            'state','reviewed_by','review_reason','reviewed_at'
        )
    """)
    op.execute("""
        CREATE TRIGGER cash_settlement_no_truncate BEFORE TRUNCATE ON rider_cash_settlements
        FOR EACH STATEMENT EXECUTE FUNCTION reject_stock_movement_changes()
    """)


def downgrade() -> None:
    op.execute("""
        DO $$
        BEGIN
            IF EXISTS (SELECT 1 FROM delivery_return_receipts)
                OR EXISTS (SELECT 1 FROM rider_cash_settlements)
            THEN
                RAISE EXCEPTION 'Delivery accounting downgrade would remove receipts';
            END IF;
        END;
        $$;
    """)
    op.drop_table("delivery_return_dispositions")
    op.drop_table("delivery_return_receipt_items")
    op.drop_index(
        op.f("ix_rider_cash_settlement_items_settlement_id"),
        table_name="rider_cash_settlement_items",
    )
    op.drop_table("rider_cash_settlement_items")
    op.drop_index(
        op.f("ix_delivery_return_receipts_task_id"), table_name="delivery_return_receipts"
    )
    op.drop_table("delivery_return_receipts")
    op.drop_index(op.f("ix_rider_cash_settlements_store_id"), table_name="rider_cash_settlements")
    op.drop_table("rider_cash_settlements")
