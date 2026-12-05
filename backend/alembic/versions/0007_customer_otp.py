"""Create customer profiles and OTP challenges."""

import sqlalchemy as sa

from alembic import op

revision = "0007_customer_otp"
down_revision = "0006_inventory_receiving"
branch_labels = None
depends_on = None


def upgrade() -> None:
    op.create_table(
        "customer_otp_challenges",
        sa.Column("id", sa.Uuid(), nullable=False),
        sa.Column("phone_e164", sa.String(length=16), nullable=False),
        sa.Column("code_digest", sa.String(length=64), nullable=False),
        sa.Column(
            "created_at",
            sa.DateTime(timezone=True),
            server_default=sa.text("now()"),
            nullable=False,
        ),
        sa.Column("expires_at", sa.DateTime(timezone=True), nullable=False),
        sa.Column("sent_at", sa.DateTime(timezone=True), nullable=True),
        sa.Column("consumed_at", sa.DateTime(timezone=True), nullable=True),
        sa.Column("superseded_at", sa.DateTime(timezone=True), nullable=True),
        sa.Column("failed_attempts", sa.Integer(), server_default="0", nullable=False),
        sa.CheckConstraint("failed_attempts BETWEEN 0 AND 5", name="ck_customer_otp_attempts"),
        sa.PrimaryKeyConstraint("id"),
    )
    op.create_index(
        "uq_customer_otp_open_phone",
        "customer_otp_challenges",
        ["phone_e164"],
        unique=True,
        postgresql_where=sa.text("superseded_at IS NULL AND consumed_at IS NULL"),
    )
    op.create_table(
        "customer_profiles",
        sa.Column("user_id", sa.Uuid(), nullable=False),
        sa.Column("account_type", sa.String(length=8), server_default="CUSTOMER", nullable=False),
        sa.Column("phone_e164", sa.String(length=16), nullable=False),
        sa.Column("phone_verified_at", sa.DateTime(timezone=True), nullable=False),
        sa.CheckConstraint("account_type = 'CUSTOMER'", name="ck_customer_profiles_account_type"),
        sa.ForeignKeyConstraint(
            ["user_id", "account_type"],
            ["users.id", "users.account_type"],
        ),
        sa.PrimaryKeyConstraint("user_id"),
        sa.UniqueConstraint("phone_e164"),
    )


def downgrade() -> None:
    op.drop_table("customer_profiles")
    op.drop_index(
        "uq_customer_otp_open_phone",
        table_name="customer_otp_challenges",
        postgresql_where=sa.text("superseded_at IS NULL AND consumed_at IS NULL"),
    )
    op.drop_table("customer_otp_challenges")
