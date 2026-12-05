"""Add verified delivery proof and separate cash and UPI collection records."""

from collections.abc import Sequence

import sqlalchemy as sa

from alembic import op

revision: str = "0018_delivery_proof"
down_revision: str | None = "0017_rider_dispatch"
branch_labels: str | Sequence[str] | None = None
depends_on: str | Sequence[str] | None = None


def upgrade() -> None:
    op.create_table(
        "delivery_door_payments",
        sa.Column("order_id", sa.Uuid(), nullable=False),
        sa.Column("attempt_id", sa.Uuid(), nullable=False),
        sa.Column("rider_id", sa.Uuid(), nullable=False),
        sa.Column("amount_paise", sa.BigInteger(), nullable=False),
        sa.Column("method", sa.String(length=4), nullable=False),
        sa.Column("provider_reference", sa.String(length=128), nullable=True),
        sa.Column("request_id", sa.Uuid(), nullable=False),
        sa.Column(
            "collected_at",
            sa.DateTime(timezone=True),
            server_default=sa.text("now()"),
            nullable=False,
        ),
        sa.CheckConstraint(
            "amount_paise > 0 AND ((method = 'CASH' AND provider_reference IS NULL)"
            " OR (method = 'UPI' AND provider_reference IS NOT NULL))",
            name="ck_delivery_door_payment_amount_method",
        ),
        sa.ForeignKeyConstraint(
            ["attempt_id"],
            ["delivery_attempts.id"],
        ),
        sa.ForeignKeyConstraint(
            ["order_id"],
            ["order_door_collections.order_id"],
        ),
        sa.ForeignKeyConstraint(
            ["rider_id"],
            ["users.id"],
        ),
        sa.PrimaryKeyConstraint("order_id"),
        sa.UniqueConstraint("provider_reference"),
    )
    op.create_table(
        "delivery_otp_challenges",
        sa.Column("id", sa.Uuid(), nullable=False),
        sa.Column("attempt_id", sa.Uuid(), nullable=False),
        sa.Column("code_digest", sa.String(length=64), nullable=False),
        sa.Column(
            "created_at",
            sa.DateTime(timezone=True),
            server_default=sa.text("now()"),
            nullable=False,
        ),
        sa.Column("expires_at", sa.DateTime(timezone=True), nullable=False),
        sa.Column("sent_at", sa.DateTime(timezone=True), nullable=True),
        sa.Column("revoked_at", sa.DateTime(timezone=True), nullable=True),
        sa.Column("consumed_at", sa.DateTime(timezone=True), nullable=True),
        sa.Column("failed_attempts", sa.Integer(), server_default="0", nullable=False),
        sa.CheckConstraint("failed_attempts BETWEEN 0 AND 5", name="ck_delivery_otp_attempts"),
        sa.ForeignKeyConstraint(
            ["attempt_id"],
            ["delivery_attempts.id"],
        ),
        sa.PrimaryKeyConstraint("id"),
    )
    op.create_index(
        "uq_delivery_open_otp",
        "delivery_otp_challenges",
        ["attempt_id"],
        unique=True,
        postgresql_where=sa.text("revoked_at IS NULL AND consumed_at IS NULL"),
    )
    op.create_table(
        "delivery_upi_sessions",
        sa.Column("id", sa.Uuid(), nullable=False),
        sa.Column("order_id", sa.Uuid(), nullable=False),
        sa.Column("attempt_id", sa.Uuid(), nullable=False),
        sa.Column("amount_paise", sa.BigInteger(), nullable=False),
        sa.Column("state", sa.String(length=8), server_default="CREATING", nullable=False),
        sa.Column("qr_id", sa.String(length=96), nullable=True),
        sa.Column("image_url", sa.String(length=512), nullable=True),
        sa.Column("expires_at", sa.DateTime(timezone=True), nullable=False),
        sa.CheckConstraint(
            "amount_paise > 0 AND state IN ('CREATING','OPEN','PAID','REVIEW')",
            name="ck_delivery_upi_state",
        ),
        sa.ForeignKeyConstraint(
            ["attempt_id"],
            ["delivery_attempts.id"],
        ),
        sa.ForeignKeyConstraint(
            ["order_id"],
            ["order_door_collections.order_id"],
        ),
        sa.PrimaryKeyConstraint("id"),
        sa.UniqueConstraint("order_id"),
        sa.UniqueConstraint("qr_id"),
    )
    op.create_table(
        "delivery_proofs",
        sa.Column("attempt_id", sa.Uuid(), nullable=False),
        sa.Column("order_id", sa.Uuid(), nullable=False),
        sa.Column("challenge_id", sa.Uuid(), nullable=False),
        sa.Column("rider_id", sa.Uuid(), nullable=False),
        sa.Column("request_id", sa.Uuid(), nullable=False),
        sa.Column("bag_count", sa.Integer(), nullable=False),
        sa.Column("verified_at", sa.DateTime(timezone=True), nullable=False),
        sa.CheckConstraint("bag_count > 0", name="ck_delivery_proof_bag_count"),
        sa.ForeignKeyConstraint(
            ["attempt_id"],
            ["delivery_attempts.id"],
        ),
        sa.ForeignKeyConstraint(
            ["challenge_id"],
            ["delivery_otp_challenges.id"],
        ),
        sa.ForeignKeyConstraint(
            ["order_id"],
            ["orders.id"],
        ),
        sa.ForeignKeyConstraint(
            ["rider_id"],
            ["users.id"],
        ),
        sa.PrimaryKeyConstraint("attempt_id"),
        sa.UniqueConstraint("challenge_id"),
        sa.UniqueConstraint("order_id"),
    )
    for table in ("delivery_proofs", "delivery_door_payments"):
        op.execute(f"""
            CREATE TRIGGER delivery_proof_append_only
            BEFORE UPDATE OR DELETE OR TRUNCATE ON {table}
            FOR EACH STATEMENT EXECUTE FUNCTION reject_stock_movement_changes()
        """)
    for table, arguments in (
        ("delivery_otp_challenges", "'sent_at','revoked_at','consumed_at','failed_attempts'"),
        ("delivery_upi_sessions", "'state','qr_id','image_url','expires_at'"),
    ):
        op.execute(f"""
            CREATE TRIGGER delivery_verifier_immutable BEFORE UPDATE OR DELETE ON {table}
            FOR EACH ROW EXECUTE FUNCTION protect_commerce_snapshot({arguments})
        """)
        op.execute(f"""
            CREATE TRIGGER delivery_verifier_no_truncate BEFORE TRUNCATE ON {table}
            FOR EACH STATEMENT EXECUTE FUNCTION reject_stock_movement_changes()
        """)


def downgrade() -> None:
    op.execute("""
        DO $$
        BEGIN
            IF EXISTS (SELECT 1 FROM delivery_door_payments)
                OR EXISTS (SELECT 1 FROM delivery_proofs)
                OR EXISTS (SELECT 1 FROM delivery_otp_challenges)
                OR EXISTS (SELECT 1 FROM delivery_upi_sessions)
            THEN
                RAISE EXCEPTION 'Delivery proof downgrade would remove financial or proof history';
            END IF;
        END;
        $$;
    """)
    op.drop_table("delivery_proofs")
    op.drop_table("delivery_upi_sessions")
    op.drop_index(
        "uq_delivery_open_otp",
        table_name="delivery_otp_challenges",
        postgresql_where=sa.text("revoked_at IS NULL AND consumed_at IS NULL"),
    )
    op.drop_table("delivery_otp_challenges")
    op.drop_table("delivery_door_payments")
