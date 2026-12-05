"""Add customer addresses, store operating calendars and delivery configuration."""

from collections.abc import Sequence

import sqlalchemy as sa
from sqlalchemy.dialects import postgresql

from alembic import op

revision: str = "0011_delivery_foundation"
down_revision: str | None = "0010_inventory_integrity"
branch_labels: str | Sequence[str] | None = None
depends_on: str | Sequence[str] | None = None


def upgrade() -> None:
    op.execute("CREATE EXTENSION IF NOT EXISTS btree_gist WITH SCHEMA public")
    op.create_table(
        "delivery_tax_profiles",
        sa.Column("id", sa.Uuid(), nullable=False),
        sa.Column("classification_id", sa.Uuid(), nullable=False),
        sa.Column("starts_at", sa.DateTime(timezone=True), nullable=False),
        sa.Column("ends_at", sa.DateTime(timezone=True), nullable=False),
        sa.Column("rate_basis_points", sa.Integer(), nullable=False),
        sa.Column("tax_inclusive", sa.Boolean(), nullable=False),
        sa.Column("revision", sa.Integer(), nullable=False),
        sa.Column("actor_id", sa.Uuid(), nullable=False),
        sa.Column("reason", sa.String(length=500), nullable=False),
        sa.Column(
            "created_at",
            sa.DateTime(timezone=True),
            server_default=sa.text("now()"),
            nullable=False,
        ),
        postgresql.ExcludeConstraint(
            (sa.column("classification_id"), "="),
            (sa.text("tstzrange(starts_at, ends_at, '[)')"), "&&"),
            using="gist",
            name="ex_delivery_tax_profile_period",
            ops={"classification_id": "public.gist_uuid_ops"},
        ),
        sa.CheckConstraint(
            "starts_at < ends_at AND rate_basis_points BETWEEN 0 AND 10000 AND revision > 0",
            name="ck_delivery_tax_profile_bounds",
        ),
        sa.ForeignKeyConstraint(
            ["actor_id"],
            ["users.id"],
        ),
        sa.ForeignKeyConstraint(
            ["classification_id"],
            ["tax_classifications.id"],
        ),
        sa.PrimaryKeyConstraint("id"),
        sa.UniqueConstraint(
            "classification_id", "revision", name="uq_delivery_tax_profile_revision"
        ),
    )
    op.create_table(
        "capacity_policies",
        sa.Column("id", sa.Uuid(), nullable=False),
        sa.Column("store_id", sa.Uuid(), nullable=False),
        sa.Column("starts_at", sa.DateTime(timezone=True), nullable=False),
        sa.Column("ends_at", sa.DateTime(timezone=True), nullable=False),
        sa.Column("window_minutes", sa.Integer(), server_default="30", nullable=False),
        sa.Column("max_orders", sa.Integer(), nullable=False),
        sa.Column("max_item_units", sa.Integer(), nullable=False),
        sa.Column("status", sa.String(length=8), server_default="ACTIVE", nullable=False),
        sa.Column("revision", sa.Integer(), nullable=False),
        sa.Column("actor_id", sa.Uuid(), nullable=False),
        sa.Column("reason", sa.String(length=500), nullable=False),
        sa.Column(
            "created_at",
            sa.DateTime(timezone=True),
            server_default=sa.text("now()"),
            nullable=False,
        ),
        postgresql.ExcludeConstraint(
            (sa.column("store_id"), "="),
            (sa.text("tstzrange(starts_at, ends_at, '[)')"), "&&"),
            using="gist",
            name="ex_capacity_policy_period",
            ops={"store_id": "public.gist_uuid_ops"},
        ),
        sa.CheckConstraint(
            "starts_at < ends_at AND window_minutes BETWEEN 5 AND 240"
            " AND max_orders > 0 AND max_item_units > 0 AND revision > 0"
            " AND status IN ('ACTIVE','DISABLED')",
            name="ck_capacity_policy_bounds",
        ),
        sa.ForeignKeyConstraint(
            ["actor_id"],
            ["users.id"],
        ),
        sa.ForeignKeyConstraint(
            ["store_id"],
            ["stores.id"],
        ),
        sa.PrimaryKeyConstraint("id"),
        sa.UniqueConstraint(
            "id", "store_id", "max_orders", "max_item_units", name="uq_capacity_policy_limits"
        ),
        sa.UniqueConstraint("store_id", "revision", name="uq_capacity_policy_revision"),
    )
    op.create_table(
        "customer_addresses",
        sa.Column("id", sa.Uuid(), nullable=False),
        sa.Column("customer_id", sa.Uuid(), nullable=False),
        sa.Column("label", sa.String(length=40), nullable=False),
        sa.Column("recipient_name", sa.String(length=120), nullable=False),
        sa.Column("contact_phone", sa.String(length=16), nullable=False),
        sa.Column("building", sa.String(length=160), nullable=False),
        sa.Column("street", sa.String(length=160), nullable=False),
        sa.Column("locality", sa.String(length=120), nullable=False),
        sa.Column("landmark", sa.String(length=160), nullable=True),
        sa.Column("city", sa.String(length=100), nullable=False),
        sa.Column("state", sa.String(length=100), nullable=False),
        sa.Column("postal_code", sa.String(length=6), nullable=False),
        sa.Column("country_code", sa.String(length=2), server_default="IN", nullable=False),
        sa.Column("latitude", sa.Numeric(precision=9, scale=6), nullable=True),
        sa.Column("longitude", sa.Numeric(precision=9, scale=6), nullable=True),
        sa.Column("delivery_instructions", sa.String(length=500), nullable=True),
        sa.Column("is_default", sa.Boolean(), server_default=sa.text("false"), nullable=False),
        sa.Column("revision", sa.Integer(), server_default="1", nullable=False),
        sa.Column(
            "created_at",
            sa.DateTime(timezone=True),
            server_default=sa.text("now()"),
            nullable=False,
        ),
        sa.Column(
            "updated_at",
            sa.DateTime(timezone=True),
            server_default=sa.text("now()"),
            nullable=False,
        ),
        sa.Column("archived_at", sa.DateTime(timezone=True), nullable=True),
        sa.CheckConstraint("contact_phone ~ '^[+][1-9][0-9]{7,14}$'", name="ck_address_phone"),
        sa.CheckConstraint("country_code = 'IN'", name="ck_address_country"),
        sa.CheckConstraint("postal_code ~ '^[1-9][0-9]{5}$'", name="ck_address_postal_code"),
        sa.CheckConstraint(
            "(latitude IS NULL AND longitude IS NULL) OR"
            " (latitude IS NOT NULL AND longitude IS NOT NULL"
            " AND latitude BETWEEN -90 AND 90 AND longitude BETWEEN -180 AND 180)",
            name="ck_address_coordinates",
        ),
        sa.CheckConstraint(
            "revision > 0 AND (archived_at IS NULL OR NOT is_default)",
            name="ck_address_revision_state",
        ),
        sa.ForeignKeyConstraint(
            ["customer_id"],
            ["customer_profiles.user_id"],
        ),
        sa.PrimaryKeyConstraint("id"),
    )
    op.create_index(
        "ix_customer_addresses_owner", "customer_addresses", ["customer_id", "id"], unique=False
    )
    op.create_index(
        "uq_customer_address_active_default",
        "customer_addresses",
        ["customer_id"],
        unique=True,
        postgresql_where=sa.text("is_default AND archived_at IS NULL"),
    )
    op.create_table(
        "store_closures",
        sa.Column("id", sa.Uuid(), nullable=False),
        sa.Column("store_id", sa.Uuid(), nullable=False),
        sa.Column("starts_at", sa.DateTime(timezone=True), nullable=False),
        sa.Column("ends_at", sa.DateTime(timezone=True), nullable=False),
        sa.Column("reason", sa.String(length=500), nullable=False),
        sa.Column("actor_id", sa.Uuid(), nullable=False),
        sa.Column("revision", sa.Integer(), server_default="1", nullable=False),
        sa.Column(
            "created_at",
            sa.DateTime(timezone=True),
            server_default=sa.text("now()"),
            nullable=False,
        ),
        sa.Column("cancelled_at", sa.DateTime(timezone=True), nullable=True),
        sa.Column("cancelled_by", sa.Uuid(), nullable=True),
        sa.Column("cancellation_reason", sa.String(length=500), nullable=True),
        sa.CheckConstraint(
            "(revision = 1 AND cancelled_at IS NULL AND cancelled_by IS NULL"
            " AND cancellation_reason IS NULL) OR (revision = 2 AND cancelled_at IS NOT NULL"
            " AND cancelled_by IS NOT NULL AND cancellation_reason IS NOT NULL)",
            name="ck_store_closure_state",
        ),
        sa.CheckConstraint("starts_at < ends_at", name="ck_store_closure_bounds"),
        sa.ForeignKeyConstraint(
            ["actor_id"],
            ["users.id"],
        ),
        sa.ForeignKeyConstraint(
            ["cancelled_by"],
            ["users.id"],
        ),
        sa.ForeignKeyConstraint(
            ["store_id"],
            ["stores.id"],
        ),
        sa.PrimaryKeyConstraint("id"),
    )
    op.create_index(
        "ix_store_closure_period",
        "store_closures",
        ["store_id", "starts_at", "ends_at"],
        unique=False,
    )
    op.create_table(
        "store_schedules",
        sa.Column("id", sa.Uuid(), nullable=False),
        sa.Column("store_id", sa.Uuid(), nullable=False),
        sa.Column("effective_from", sa.Date(), nullable=False),
        sa.Column("effective_to", sa.Date(), nullable=False),
        sa.Column("revision", sa.Integer(), nullable=False),
        sa.Column("actor_id", sa.Uuid(), nullable=False),
        sa.Column("reason", sa.String(length=500), nullable=False),
        sa.Column(
            "created_at",
            sa.DateTime(timezone=True),
            server_default=sa.text("now()"),
            nullable=False,
        ),
        postgresql.ExcludeConstraint(
            (sa.column("store_id"), "="),
            (sa.text("daterange(effective_from, effective_to, '[)')"), "&&"),
            using="gist",
            name="ex_store_schedule_dates",
            ops={"store_id": "public.gist_uuid_ops"},
        ),
        sa.CheckConstraint(
            "effective_from < effective_to AND revision > 0", name="ck_schedule_bounds"
        ),
        sa.ForeignKeyConstraint(
            ["actor_id"],
            ["users.id"],
        ),
        sa.ForeignKeyConstraint(
            ["store_id"],
            ["stores.id"],
        ),
        sa.PrimaryKeyConstraint("id"),
        sa.UniqueConstraint("store_id", "revision", name="uq_schedule_revision"),
    )
    op.create_table(
        "capacity_windows",
        sa.Column("id", sa.Uuid(), nullable=False),
        sa.Column("policy_id", sa.Uuid(), nullable=False),
        sa.Column("store_id", sa.Uuid(), nullable=False),
        sa.Column("starts_at", sa.DateTime(timezone=True), nullable=False),
        sa.Column("ends_at", sa.DateTime(timezone=True), nullable=False),
        sa.Column("max_orders", sa.Integer(), nullable=False),
        sa.Column("max_item_units", sa.Integer(), nullable=False),
        sa.Column("held_orders", sa.Integer(), server_default="0", nullable=False),
        sa.Column("committed_orders", sa.Integer(), server_default="0", nullable=False),
        sa.Column("consumed_orders", sa.Integer(), server_default="0", nullable=False),
        sa.Column("held_item_units", sa.Integer(), server_default="0", nullable=False),
        sa.Column("committed_item_units", sa.Integer(), server_default="0", nullable=False),
        sa.Column("consumed_item_units", sa.Integer(), server_default="0", nullable=False),
        sa.Column("status", sa.String(length=9), server_default="OPEN", nullable=False),
        sa.Column("revision", sa.Integer(), server_default="1", nullable=False),
        sa.Column(
            "created_at",
            sa.DateTime(timezone=True),
            server_default=sa.text("now()"),
            nullable=False,
        ),
        postgresql.ExcludeConstraint(
            (sa.column("store_id"), "="),
            (sa.text("tstzrange(starts_at, ends_at, '[)')"), "&&"),
            using="gist",
            name="ex_capacity_window_period",
            ops={"store_id": "public.gist_uuid_ops"},
        ),
        sa.CheckConstraint(
            "starts_at < ends_at AND revision > 0 AND status IN ('OPEN','SUSPENDED')",
            name="ck_capacity_window_bounds",
        ),
        sa.CheckConstraint(
            "held_item_units >= 0 AND committed_item_units >= 0 AND consumed_item_units >= 0"
            " AND held_item_units::bigint + committed_item_units + consumed_item_units"
            " <= max_item_units",
            name="ck_capacity_window_item_units",
        ),
        sa.CheckConstraint(
            "held_orders >= 0 AND committed_orders >= 0 AND consumed_orders >= 0"
            " AND held_orders::bigint + committed_orders + consumed_orders <= max_orders",
            name="ck_capacity_window_orders",
        ),
        sa.ForeignKeyConstraint(
            ["policy_id", "store_id", "max_orders", "max_item_units"],
            [
                "capacity_policies.id",
                "capacity_policies.store_id",
                "capacity_policies.max_orders",
                "capacity_policies.max_item_units",
            ],
        ),
        sa.PrimaryKeyConstraint("id"),
        sa.UniqueConstraint("store_id", "starts_at", name="uq_capacity_window_start"),
    )
    op.create_table(
        "delivery_fee_rules",
        sa.Column("id", sa.Uuid(), nullable=False),
        sa.Column("store_id", sa.Uuid(), nullable=False),
        sa.Column("service_area_id", sa.Uuid(), nullable=False),
        sa.Column("fee_paise", sa.BigInteger(), nullable=False),
        sa.Column("currency", sa.String(length=3), server_default="INR", nullable=False),
        sa.Column("tax_profile_id", sa.Uuid(), nullable=False),
        sa.Column("starts_at", sa.DateTime(timezone=True), nullable=False),
        sa.Column("ends_at", sa.DateTime(timezone=True), nullable=False),
        sa.Column("status", sa.String(length=8), server_default="ACTIVE", nullable=False),
        sa.Column("revision", sa.Integer(), nullable=False),
        sa.Column("actor_id", sa.Uuid(), nullable=False),
        sa.Column("reason", sa.String(length=500), nullable=False),
        sa.Column(
            "created_at",
            sa.DateTime(timezone=True),
            server_default=sa.text("now()"),
            nullable=False,
        ),
        postgresql.ExcludeConstraint(
            (sa.column("store_id"), "="),
            (sa.column("service_area_id"), "="),
            (sa.text("tstzrange(starts_at, ends_at, '[)')"), "&&"),
            using="gist",
            name="ex_delivery_fee_period",
            ops={"store_id": "public.gist_uuid_ops", "service_area_id": "public.gist_uuid_ops"},
        ),
        sa.CheckConstraint(
            "fee_paise >= 0 AND currency = 'INR' AND revision > 0", name="ck_delivery_fee_amount"
        ),
        sa.CheckConstraint(
            "starts_at < ends_at AND status IN ('ACTIVE','DISABLED')", name="ck_delivery_fee_period"
        ),
        sa.ForeignKeyConstraint(
            ["actor_id"],
            ["users.id"],
        ),
        sa.ForeignKeyConstraint(
            ["store_id", "service_area_id"],
            ["store_service_areas.store_id", "store_service_areas.service_area_id"],
        ),
        sa.ForeignKeyConstraint(
            ["tax_profile_id"],
            ["delivery_tax_profiles.id"],
        ),
        sa.PrimaryKeyConstraint("id"),
        sa.UniqueConstraint(
            "store_id", "service_area_id", "revision", name="uq_delivery_fee_revision"
        ),
    )
    op.create_table(
        "store_operating_hours",
        sa.Column("schedule_id", sa.Uuid(), nullable=False),
        sa.Column("weekday", sa.Integer(), nullable=False),
        sa.Column("opens_minute", sa.Integer(), nullable=False),
        sa.Column("closes_minute", sa.Integer(), nullable=False),
        postgresql.ExcludeConstraint(
            (sa.column("schedule_id"), "="),
            (sa.column("weekday"), "="),
            (sa.text("int4range(opens_minute, closes_minute, '[)')"), "&&"),
            using="gist",
            name="ex_schedule_weekday_minutes",
            ops={"schedule_id": "public.gist_uuid_ops", "weekday": "public.gist_int4_ops"},
        ),
        sa.CheckConstraint(
            "weekday BETWEEN 0 AND 6 AND opens_minute >= 0 AND opens_minute < closes_minute"
            " AND closes_minute <= 1440",
            name="ck_operating_hours_bounds",
        ),
        sa.ForeignKeyConstraint(
            ["schedule_id"],
            ["store_schedules.id"],
        ),
        sa.PrimaryKeyConstraint("schedule_id", "weekday", "opens_minute"),
    )
    op.execute("""
        CREATE FUNCTION reject_delivery_version_changes() RETURNS trigger LANGUAGE plpgsql AS $$
        BEGIN
            RAISE EXCEPTION 'Delivery configuration versions are immutable' USING ERRCODE = '55000';
        END;
        $$;
    """)
    for table in (
        "delivery_tax_profiles",
        "store_schedules",
        "store_operating_hours",
        "delivery_fee_rules",
        "capacity_policies",
    ):
        op.execute(f"""
            CREATE TRIGGER delivery_version_immutable
            BEFORE UPDATE OR DELETE OR TRUNCATE ON {table}
            FOR EACH STATEMENT EXECUTE FUNCTION reject_delivery_version_changes()
        """)
    op.execute("""
        CREATE FUNCTION protect_capacity_window_policy() RETURNS trigger LANGUAGE plpgsql AS $$
        BEGIN
            IF (NEW.id, NEW.store_id, NEW.policy_id, NEW.starts_at, NEW.ends_at,
                NEW.max_orders, NEW.max_item_units, NEW.created_at) IS DISTINCT FROM
               (OLD.id, OLD.store_id, OLD.policy_id, OLD.starts_at, OLD.ends_at,
                OLD.max_orders, OLD.max_item_units, OLD.created_at)
            THEN
                RAISE EXCEPTION 'Capacity window policy and bounds are immutable'
                    USING ERRCODE = '55000';
            END IF;
            RETURN NEW;
        END;
        $$;
    """)
    op.execute("""
        CREATE TRIGGER capacity_window_policy_immutable BEFORE UPDATE ON capacity_windows
        FOR EACH ROW EXECUTE FUNCTION protect_capacity_window_policy()
    """)


def downgrade() -> None:
    # ### commands auto generated by Alembic - please adjust! ###
    op.drop_table("store_operating_hours")
    op.drop_table("delivery_fee_rules")
    op.drop_table("capacity_windows")
    op.drop_table("store_schedules")
    op.drop_index("ix_store_closure_period", table_name="store_closures")
    op.drop_table("store_closures")
    op.drop_index(
        "uq_customer_address_active_default",
        table_name="customer_addresses",
        postgresql_where=sa.text("is_default AND archived_at IS NULL"),
    )
    op.drop_index("ix_customer_addresses_owner", table_name="customer_addresses")
    op.drop_table("customer_addresses")
    op.drop_table("capacity_policies")
    op.drop_table("delivery_tax_profiles")
    op.execute("DROP FUNCTION reject_delivery_version_changes()")
    op.execute("DROP FUNCTION protect_capacity_window_policy()")
