"""Track individual payment attempt state and immutable refund item allocations."""

import sqlalchemy as sa

from alembic import op

revision = "0015_payment_accounting"
down_revision = "0014_assisted_orders"
branch_labels = None
depends_on = None


def _attempt_history(allowed: str) -> None:
    op.execute("DROP TRIGGER payments_immutable ON payment_attempts")
    op.execute(f"""
        CREATE TRIGGER payments_immutable BEFORE UPDATE OR DELETE ON payment_attempts
        FOR EACH ROW EXECUTE FUNCTION protect_commerce_snapshot({allowed})
    """)


def upgrade() -> None:
    op.add_column(
        "payment_attempts",
        sa.Column("state", sa.String(12), nullable=False, server_default="CREATING"),
    )
    op.create_check_constraint(
        "ck_payment_attempt_state",
        "payment_attempts",
        "state IN ('CREATING','OPEN','FAILED','EXPIRED','CAPTURED')",
    )
    _attempt_history("'remote_link_id','hosted_url','checked_at','state'")
    op.execute("""
        UPDATE payment_attempts AS a
        SET state = CASE
            WHEN EXISTS (SELECT 1 FROM payment_captures AS c WHERE c.attempt_id = a.id)
                THEN 'CAPTURED'
            WHEN a.remote_link_id IS NOT NULL THEN 'OPEN'
            ELSE 'CREATING'
        END
    """)
    op.create_table(
        "payment_refund_item_allocations",
        sa.Column(
            "refund_id", sa.Uuid(), sa.ForeignKey("payment_refund_requests.id"), primary_key=True
        ),
        sa.Column("order_item_id", sa.Uuid(), sa.ForeignKey("order_items.id"), primary_key=True),
        sa.Column("amount_paise", sa.BigInteger(), nullable=False),
        sa.CheckConstraint("amount_paise > 0", name="ck_refund_item_allocation_amount"),
    )
    op.execute("""
        CREATE TRIGGER refund_item_allocations_append_only
        BEFORE UPDATE OR DELETE OR TRUNCATE ON payment_refund_item_allocations
        FOR EACH STATEMENT EXECUTE FUNCTION reject_stock_movement_changes()
    """)


def downgrade() -> None:
    op.execute("""
        DO $$
        BEGIN
            IF EXISTS (SELECT 1 FROM payment_refund_item_allocations)
                OR EXISTS (SELECT 1 FROM payment_attempts WHERE state IN ('FAILED','EXPIRED'))
            THEN
                RAISE EXCEPTION 'Payment downgrade would remove attempt and allocation history';
            END IF;
        END;
        $$;
    """)
    op.drop_table("payment_refund_item_allocations")
    _attempt_history("'remote_link_id','hosted_url','checked_at'")
    op.drop_constraint("ck_payment_attempt_state", "payment_attempts", type_="check")
    op.drop_column("payment_attempts", "state")
