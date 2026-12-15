from uuid import UUID

from sqlalchemy import func, or_, select, update
from sqlalchemy.ext.asyncio import AsyncSession

from app.modules.audit.service import record_event
from app.modules.identity.authorization import RoleCode
from app.modules.identity.models import User, UserRole


async def _lock_user(session: AsyncSession, user_id: UUID) -> str:
    account_type = await session.scalar(
        select(User.account_type).where(User.id == user_id).with_for_update()
    )
    if account_type is None:
        raise ValueError("Unknown user")
    return account_type


async def grant_role(
    session: AsyncSession,
    *,
    user_id: UUID,
    role: RoleCode,
    request_id: UUID,
    store_id: UUID | None = None,
    granted_by_id: UUID | None = None,
) -> UserRole:
    """Record an authorized grant, in the caller's transaction."""
    account_type = await _lock_user(session, user_id)
    expected_account_type = "CUSTOMER" if role == RoleCode.CUSTOMER else "STAFF"
    global_role = role in (RoleCode.CUSTOMER, RoleCode.SUPER_ADMIN)
    if account_type != expected_account_type or global_role != (store_id is None):
        raise ValueError("Role is incompatible with the account type or store scope")

    existing = await session.scalar(
        select(UserRole)
        .where(UserRole.user_id == user_id, UserRole.request_id == request_id)
        .execution_options(populate_existing=True)
    )
    if existing is not None:
        if (existing.role_code, existing.store_id, existing.granted_by_id) != (
            role,
            store_id,
            granted_by_id,
        ):
            raise ValueError("Role grant request ID already used with different details")
        return existing

    active = select(UserRole.id).where(UserRole.user_id == user_id, UserRole.revoked_at.is_(None))
    if store_id is not None:
        active = active.where(
            or_(
                UserRole.store_id.is_(None),
                (UserRole.store_id == store_id) & (UserRole.role_code == role),
            )
        )
    if await session.scalar(active.limit(1)) is not None:
        raise ValueError("An active role conflicts with this assignment")

    assignment = UserRole(
        user_id=user_id,
        account_type=account_type,
        role_code=role,
        store_id=store_id,
        request_id=request_id,
        granted_by_id=granted_by_id,
    )
    session.add(assignment)
    await session.flush()
    record_event(
        session,
        action="identity.role.grant",
        outcome="SUCCESS",
        target_type="role_assignment",
        target_id=assignment.id,
        actor_user_id=granted_by_id,
        store_id=store_id,
        request_id=request_id,
        facts={"role_code": role.value, "user_id": str(user_id)},
    )
    return assignment


async def revoke_role(
    session: AsyncSession, assignment_id: UUID, *, revoked_by_id: UUID | None = None
) -> None:
    """Revoke a specific grant, preserving its original revocation on retry."""
    user_id = await session.scalar(select(UserRole.user_id).where(UserRole.id == assignment_id))
    if user_id is None:
        raise ValueError("Unknown role assignment")
    await _lock_user(session, user_id)
    result = await session.execute(
        update(UserRole)
        .where(UserRole.id == assignment_id, UserRole.revoked_at.is_(None))
        .values(revoked_at=func.now(), revoked_by_id=revoked_by_id)
        .returning(UserRole.role_code, UserRole.store_id)
    )
    revoked = result.one_or_none()
    if revoked is not None:
        role_code, store_id = revoked
        record_event(
            session,
            action="identity.role.revoke",
            outcome="SUCCESS",
            target_type="role_assignment",
            target_id=assignment_id,
            actor_user_id=revoked_by_id,
            store_id=store_id,
            facts={"role_code": role_code, "user_id": str(user_id)},
        )
