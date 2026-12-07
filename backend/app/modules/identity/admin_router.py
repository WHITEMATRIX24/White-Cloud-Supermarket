from typing import Literal
from uuid import UUID

from fastapi import APIRouter, Depends
from pydantic import BaseModel
from sqlalchemy import select

from app.core.idempotency import commit_command
from app.core.problems import CommandProblem
from app.modules.catalogue.router import WRITE_ERRORS, Actor, Db, RequestId, WorkflowRoute
from app.modules.identity.address_router import private_address_response
from app.modules.identity.assignments import grant_role
from app.modules.identity.authorization import PermissionCode, RoleCode, has_permission
from app.modules.identity.models import RolePermission, User, UserRole
from app.modules.identity.staff_models import MfaCredential, StaffProfile
from app.modules.orders.carts import Body
from app.modules.orders.router import Limit
from app.modules.platform.stores import is_active_store

router = APIRouter(
    prefix="/admin/staff",
    route_class=WorkflowRoute,
    tags=["staff administration"],
    responses=WRITE_ERRORS,
    dependencies=[Depends(private_address_response)],
)


class GrantView(BaseModel):
    id: UUID
    role_code: str
    store_id: UUID | None
    permissions: list[str]


class AccountView(BaseModel):
    id: UUID
    login_name: str
    display_name: str
    employee_code: str
    status: str
    mfa_enrolled: bool
    roles: list[GrantView]


class AccountPage(BaseModel):
    items: list[AccountView]
    next_after: UUID | None


class Assignment(Body):
    role: Literal["RECEIVER", "PICKER_PACKER", "RIDER", "CALL_DESK_AGENT", "MANAGER"]
    store_id: UUID


async def _permissions(db: Db) -> dict[str, list[str]]:
    result: dict[str, list[str]] = {}
    rows = await db.execute(
        select(RolePermission.role_code, RolePermission.permission_code).order_by(
            RolePermission.permission_code
        )
    )
    for code, permission in rows:
        result.setdefault(code, []).append(permission)
    return result


@router.get("")
async def list_staff(
    db: Db, actor: Actor, after: UUID | None = None, limit: Limit = 25
) -> AccountPage:
    if not await has_permission(db, actor, PermissionCode.PLATFORM_USERS):
        raise CommandProblem(403, "PLATFORM_SCOPE_DENIED")
    query = (
        select(StaffProfile, User.status, MfaCredential.staff_id.is_not(None))
        .join(User, User.id == StaffProfile.user_id)
        .outerjoin(MfaCredential, MfaCredential.staff_id == StaffProfile.user_id)
        .order_by(StaffProfile.user_id)
        .limit(limit + 1)
    )
    if after:
        query = query.where(StaffProfile.user_id > after)
    rows = (await db.execute(query)).all()
    grants = await db.scalars(
        select(UserRole)
        .where(
            UserRole.user_id.in_([profile.user_id for profile, _, _ in rows[:limit]]),
            UserRole.revoked_at.is_(None),
        )
        .order_by(UserRole.role_code, UserRole.store_id)
    )
    permissions = await _permissions(db)
    by_actor: dict[UUID, list[GrantView]] = {}
    for grant in grants:
        by_actor.setdefault(grant.user_id, []).append(
            GrantView(
                id=grant.id,
                role_code=grant.role_code,
                store_id=grant.store_id,
                permissions=permissions.get(grant.role_code, []),
            )
        )
    return AccountPage(
        items=[
            AccountView(
                id=profile.user_id,
                login_name=profile.login_name,
                display_name=profile.display_name,
                employee_code=profile.employee_code,
                status=status,
                mfa_enrolled=enrolled,
                roles=by_actor.get(profile.user_id, []),
            )
            for profile, status, enrolled in rows[:limit]
        ],
        next_after=rows[limit - 1][0].user_id if len(rows) > limit else None,
    )


@router.post("/{user_id}/roles", status_code=201)
async def assign_role(
    user_id: UUID, body: Assignment, key: RequestId, db: Db, actor: Actor
) -> GrantView:
    if not await has_permission(db, actor, PermissionCode.PLATFORM_ROLES):
        raise CommandProblem(403, "PLATFORM_SCOPE_DENIED")

    async def execute() -> GrantView:
        if not await db.get(StaffProfile, user_id):
            raise CommandProblem(404, "STAFF_ACCOUNT_NOT_FOUND")
        if not await is_active_store(db, body.store_id):
            raise CommandProblem(404, "STORE_NOT_FOUND")
        if body.role == "MANAGER" and not await db.get(MfaCredential, user_id):
            raise CommandProblem(409, "STAFF_MFA_ENROLLMENT_REQUIRED")
        try:
            grant = await grant_role(
                db,
                user_id=user_id,
                role=RoleCode(body.role),
                store_id=body.store_id,
                request_id=key,
                granted_by_id=actor.user_id,
            )
        except ValueError as error:
            raise CommandProblem(409, "STAFF_ASSIGNMENT_CONFLICT") from error
        return GrantView(
            id=grant.id,
            role_code=grant.role_code,
            store_id=grant.store_id,
            permissions=(await _permissions(db)).get(grant.role_code, []),
        )

    return await commit_command(
        db, actor.user_id, key, f"staff:assignment:{user_id}", body, GrantView, execute
    )
