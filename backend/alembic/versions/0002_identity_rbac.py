"""Create accounts and scoped role assignments, and seed the MVP roles.

Revision ID: 0002_identity_rbac
Revises: 0001_platform_serviceability
"""

import sqlalchemy as sa

from alembic import op

revision = "0002_identity_rbac"
down_revision = "0001_platform_serviceability"
branch_labels = None
depends_on = None


STORE_REVIEW_PERMISSIONS = (
    "receipt.review",
    "ingestion.edit",
    "product.approve",
    "product.verify",
    "lot.verify",
    "lot.quarantine.decide",
    "store.listing.publish",
    "store.price.set",
    "fulfilment.monitor",
    "delivery.monitor",
    "support.decide",
    "refund.decide",
)

ROLE_SEEDS = (
    ("CUSTOMER", "Customer", False, ("customer.checkout", "customer.orders", "customer.support")),
    (
        "RECEIVER",
        "Receiver",
        False,
        (
            "receipt.submit",
            "receipt.review",
            "ingestion.edit",
            "inventory.count.capture",
            "lot.quarantine.flag",
        ),
    ),
    ("PICKER_PACKER", "Picker/Packer", False, ("fulfilment.pick_pack", "fulfilment.unpick")),
    (
        "RIDER",
        "Rider",
        False,
        ("delivery.complete", "delivery.collect", "delivery.incident.report"),
    ),
    (
        "CALL_DESK_AGENT",
        "Call-desk Agent",
        False,
        ("assisted.customer.lookup", "assisted.order.place", "assisted.call.context.report"),
    ),
    ("MANAGER", "Manager", True, STORE_REVIEW_PERMISSIONS),
    (
        "SUPER_ADMIN",
        "Super Admin",
        True,
        (
            *STORE_REVIEW_PERMISSIONS,
            "assisted.customer.lookup",
            "assisted.order.place",
            "platform.stores.manage",
            "platform.users.manage",
            "platform.roles.manage",
            "platform.rules.manage",
        ),
    ),
)

PERMISSION_SCOPES = {
    "customer.checkout": "OWNER",
    "customer.orders": "OWNER",
    "customer.support": "OWNER",
    "delivery.complete": "STORE_ASSIGNEE",
    "delivery.collect": "STORE_ASSIGNEE",
    "delivery.incident.report": "STORE_ASSIGNEE",
    "platform.stores.manage": "GLOBAL",
    "platform.users.manage": "GLOBAL",
    "platform.roles.manage": "GLOBAL",
    "platform.rules.manage": "GLOBAL",
}


def upgrade() -> None:
    op.create_table(
        "users",
        sa.Column("id", sa.Uuid(), nullable=False),
        sa.Column("account_type", sa.String(8), nullable=False),
        sa.Column("status", sa.String(12), server_default="ACTIVE", nullable=False),
        sa.Column(
            "created_at", sa.DateTime(timezone=True), server_default=sa.func.now(), nullable=False
        ),
        sa.CheckConstraint("account_type IN ('CUSTOMER', 'STAFF')", name="ck_users_account_type"),
        sa.CheckConstraint("status IN ('ACTIVE', 'SUSPENDED', 'DISABLED')", name="ck_users_status"),
        sa.PrimaryKeyConstraint("id"),
        sa.UniqueConstraint("id", "account_type", name="uq_users_id_account_type"),
    )
    roles = op.create_table(
        "roles",
        sa.Column("code", sa.String(32), primary_key=True),
        sa.Column("name", sa.String(80), nullable=False),
        sa.Column("requires_mfa", sa.Boolean(), nullable=False),
    )
    permissions = op.create_table(
        "permissions",
        sa.Column("code", sa.String(64), primary_key=True),
        sa.Column("scope", sa.String(16), nullable=False),
        sa.CheckConstraint(
            "scope IN ('GLOBAL', 'STORE', 'OWNER', 'STORE_ASSIGNEE')",
            name="ck_permissions_scope",
        ),
    )
    role_permissions = op.create_table(
        "role_permissions",
        sa.Column("role_code", sa.String(32), sa.ForeignKey("roles.code"), primary_key=True),
        sa.Column(
            "permission_code", sa.String(64), sa.ForeignKey("permissions.code"), primary_key=True
        ),
    )
    op.create_table(
        "user_roles",
        sa.Column("id", sa.Uuid(), primary_key=True),
        sa.Column("user_id", sa.Uuid(), nullable=False),
        sa.Column("account_type", sa.String(8), nullable=False),
        sa.Column("role_code", sa.String(32), sa.ForeignKey("roles.code"), nullable=False),
        sa.Column("store_id", sa.Uuid(), sa.ForeignKey("stores.id")),
        sa.Column("request_id", sa.Uuid(), nullable=False),
        sa.Column("granted_by_id", sa.Uuid(), sa.ForeignKey("users.id")),
        sa.Column(
            "granted_at", sa.DateTime(timezone=True), server_default=sa.func.now(), nullable=False
        ),
        sa.Column("revoked_by_id", sa.Uuid(), sa.ForeignKey("users.id")),
        sa.Column("revoked_at", sa.DateTime(timezone=True)),
        sa.ForeignKeyConstraint(["user_id", "account_type"], ["users.id", "users.account_type"]),
        sa.UniqueConstraint("user_id", "request_id", name="uq_user_roles_request"),
        sa.CheckConstraint(
            "(account_type = 'CUSTOMER' AND role_code = 'CUSTOMER' AND store_id IS NULL)"
            " OR (account_type = 'STAFF' AND role_code = 'SUPER_ADMIN' AND store_id IS NULL)"
            " OR (account_type = 'STAFF' AND role_code NOT IN ('CUSTOMER', 'SUPER_ADMIN')"
            " AND store_id IS NOT NULL)",
            name="ck_user_roles_scope",
        ),
        sa.CheckConstraint(
            "revoked_by_id IS NULL OR revoked_at IS NOT NULL", name="ck_user_roles_revoke"
        ),
    )
    op.create_index(
        "uq_user_roles_active_global",
        "user_roles",
        ["user_id"],
        unique=True,
        postgresql_where=sa.text("revoked_at IS NULL AND store_id IS NULL"),
    )
    op.create_index(
        "uq_user_roles_active_store",
        "user_roles",
        ["user_id", "store_id"],
        unique=True,
        postgresql_where=sa.text("revoked_at IS NULL AND store_id IS NOT NULL"),
    )
    op.create_index("ix_user_roles_store_id", "user_roles", ["store_id"])

    op.bulk_insert(
        roles,
        [{"code": code, "name": name, "requires_mfa": mfa} for code, name, mfa, _ in ROLE_SEEDS],
    )
    all_permissions = sorted({code for _, _, _, grants in ROLE_SEEDS for code in grants})
    op.bulk_insert(
        permissions,
        [{"code": code, "scope": PERMISSION_SCOPES.get(code, "STORE")} for code in all_permissions],
    )
    op.bulk_insert(
        role_permissions,
        [
            {"role_code": role, "permission_code": permission}
            for role, _, _, grants in ROLE_SEEDS
            for permission in grants
        ],
    )


def downgrade() -> None:
    op.drop_table("user_roles")
    op.drop_table("role_permissions")
    op.drop_table("permissions")
    op.drop_table("roles")
    op.drop_table("users")
