from dataclasses import dataclass
from enum import StrEnum
from uuid import UUID

from sqlalchemy import or_, select
from sqlalchemy.ext.asyncio import AsyncSession

from app.modules.identity.models import Permission, Role, RolePermission, User, UserRole


class RoleCode(StrEnum):
    CUSTOMER = "CUSTOMER"
    RECEIVER = "RECEIVER"
    PICKER_PACKER = "PICKER_PACKER"
    RIDER = "RIDER"
    CALL_DESK_AGENT = "CALL_DESK_AGENT"
    MANAGER = "MANAGER"
    SUPER_ADMIN = "SUPER_ADMIN"


class PermissionCode(StrEnum):
    CUSTOMER_CHECKOUT = "customer.checkout"
    CUSTOMER_ORDERS = "customer.orders"
    CUSTOMER_SUPPORT = "customer.support"
    RECEIPT_SUBMIT = "receipt.submit"
    RECEIPT_REVIEW = "receipt.review"
    INGESTION_EDIT = "ingestion.edit"
    COUNT_CAPTURE = "inventory.count.capture"
    PRODUCT_APPROVE = "product.approve"
    PRODUCT_VERIFY = "product.verify"
    LOT_VERIFY = "lot.verify"
    QUARANTINE_FLAG = "lot.quarantine.flag"
    QUARANTINE_DECIDE = "lot.quarantine.decide"
    STORE_PUBLISH = "store.listing.publish"
    STORE_PRICE = "store.price.set"
    PICK_PACK = "fulfilment.pick_pack"
    UNPICK = "fulfilment.unpick"
    FULFILMENT_MONITOR = "fulfilment.monitor"
    DELIVERY_COMPLETE = "delivery.complete"
    DELIVERY_COLLECT = "delivery.collect"
    DELIVERY_MONITOR = "delivery.monitor"
    DELIVERY_INCIDENT = "delivery.incident.report"
    ASSISTED_CUSTOMER_LOOKUP = "assisted.customer.lookup"
    ASSISTED_ORDER = "assisted.order.place"
    ASSISTED_CALL_CONTEXT = "assisted.call.context.report"
    SUPPORT_DECIDE = "support.decide"
    REFUND_DECIDE = "refund.decide"
    PLATFORM_STORES = "platform.stores.manage"
    PLATFORM_USERS = "platform.users.manage"
    PLATFORM_ROLES = "platform.roles.manage"
    PLATFORM_RULES = "platform.rules.manage"


@dataclass(frozen=True)
class ActorContext:
    user_id: UUID
    mfa_verified: bool = False
    session_id: UUID | None = None


async def is_super_admin(session: AsyncSession, actor: ActorContext) -> bool:
    """Check the active global role separately from the operation's own permission."""
    if not actor.mfa_verified:
        return False
    return await session.scalar(
        select(UserRole.user_id)
        .join(User, User.id == UserRole.user_id)
        .where(
            UserRole.user_id == actor.user_id,
            UserRole.role_code == RoleCode.SUPER_ADMIN,
            UserRole.store_id.is_(None),
            UserRole.revoked_at.is_(None),
            User.status == "ACTIVE",
        )
        .limit(1)
    ) is not None


async def has_permission(
    session: AsyncSession,
    actor: ActorContext,
    permission: PermissionCode,
    *,
    store_id: UUID | None = None,
    resource_user_id: UUID | None = None,
) -> bool:
    """Evaluate a trusted actor and scope supplied by the resource-owning service."""
    statement = (
        select(Permission.scope)
        .select_from(UserRole)
        .join(User, User.id == UserRole.user_id)
        .join(Role, Role.code == UserRole.role_code)
        .join(RolePermission, RolePermission.role_code == Role.code)
        .join(Permission, Permission.code == RolePermission.permission_code)
        .where(
            UserRole.user_id == actor.user_id,
            UserRole.revoked_at.is_(None),
            User.status == "ACTIVE",
            Permission.code == permission,
            or_(UserRole.store_id.is_(None), UserRole.store_id == store_id),
        )
        .limit(1)
    )
    if not actor.mfa_verified:
        statement = statement.where(Role.requires_mfa.is_(False))

    scope = await session.scalar(statement)
    match scope:
        case "GLOBAL":
            return True
        case "STORE":
            return store_id is not None
        case "OWNER":
            return resource_user_id == actor.user_id
        case "STORE_ASSIGNEE":
            return store_id is not None and resource_user_id == actor.user_id
        case _:
            return False
