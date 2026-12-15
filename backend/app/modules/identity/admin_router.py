from datetime import UTC, datetime
from typing import Annotated, Literal
from uuid import UUID

from fastapi import APIRouter, Depends, Query
from pydantic import BaseModel, Field, StringConstraints
from sqlalchemy import func, or_, select
from sqlalchemy.exc import IntegrityError

from app.core.idempotency import commit_command
from app.core.problems import CommandProblem
from app.modules.audit.models import AuditEvent
from app.modules.audit.service import record_event
from app.modules.catalogue.router import WRITE_ERRORS, Actor, Db, RequestId, WorkflowRoute
from app.modules.identity.address_router import private_address_response
from app.modules.identity.assignments import grant_role, revoke_role
from app.modules.identity.authorization import PermissionCode, RoleCode, has_permission
from app.modules.identity.enrollment import (
    PREFIX,
    enrollment_code,
    enrollment_expiry,
    enrollment_hash,
    revoke_staff_sessions,
)
from app.modules.identity.models import RolePermission, User, UserRole
from app.modules.identity.provision_staff import provision_staff
from app.modules.identity.staff_models import MfaCredential, StaffCredential, StaffProfile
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
workspace_router = APIRouter(
    route_class=WorkflowRoute,
    tags=["staff administration"],
    dependencies=[Depends(private_address_response)],
    responses=WRITE_ERRORS,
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


class AssignmentChoice(BaseModel):
    id: UUID
    label: str
    detail: str


@workspace_router.get("/manager/stores/{store_id}/staff-options/{kind}")
async def staff_options(
    store_id: UUID,
    kind: Literal["riders", "pickers"],
    db: Db,
    actor: Actor,
    q: Annotated[str, Query(max_length=64)] = "",
    limit: Limit = 25,
) -> list[AssignmentChoice]:
    role, permission = (
        (RoleCode.RIDER, PermissionCode.DELIVERY_MONITOR)
        if kind == "riders"
        else (RoleCode.PICKER_PACKER, PermissionCode.FULFILMENT_MONITOR)
    )
    if not await has_permission(db, actor, permission, store_id=store_id):
        raise CommandProblem(403, "STORE_SCOPE_DENIED")
    statement = (
        select(StaffProfile)
        .join(User, User.id == StaffProfile.user_id)
        .join(UserRole, UserRole.user_id == User.id)
        .where(
            UserRole.store_id == store_id,
            UserRole.role_code == role,
            UserRole.revoked_at.is_(None),
            User.status == "ACTIVE",
        )
    )
    if q.strip():
        statement = statement.where(StaffProfile.display_name.icontains(q.strip(), autoescape=True))
    profiles = await db.scalars(
        statement.order_by(StaffProfile.display_name, StaffProfile.user_id).limit(limit)
    )
    return [
        AssignmentChoice(
            id=profile.user_id, label=profile.display_name, detail=profile.employee_code
        )
        for profile in profiles
    ]


Reason = Annotated[str, StringConstraints(strip_whitespace=True, min_length=3, max_length=160)]


class StaffDecision(Body):
    reason: Reason


class Assignment(StaffDecision):
    role: Literal["RECEIVER", "PICKER_PACKER", "RIDER", "CALL_DESK_AGENT", "MANAGER"]
    store_id: UUID


class Provision(Assignment):
    login_name: str = Field(min_length=3, max_length=64)
    employee_code: str = Field(min_length=1, max_length=64)
    display_name: str = Field(min_length=1, max_length=120)


class CredentialRequest(StaffDecision):
    enroll_mfa: bool = False


class StatusRequest(StaffDecision):
    expected_status: Literal["ACTIVE", "DISABLED", "SUSPENDED"]
    status: Literal["ACTIVE", "DISABLED"]


class AccountChange(BaseModel):
    user_id: UUID
    status: str
    sessions_revoked: int = 0


class EnrollmentOffer(AccountChange):
    enrollment_code: str | None
    expires_at: datetime | None


async def _authorize(db: Db, actor: Actor, permission: PermissionCode, *, write=False) -> None:
    if write:
        # Serialize privileged changes across accounts, including the last-admin check.
        await db.execute(select(func.pg_advisory_xact_lock(873001409)))
    if not actor.mfa_verified or not await has_permission(db, actor, permission):
        raise CommandProblem(403, "PLATFORM_SCOPE_DENIED")


async def _account(db: Db, user_id: UUID) -> User:
    account = await db.get(User, user_id, with_for_update=True, populate_existing=True)
    if not account or account.account_type != "STAFF" or not await db.get(StaffProfile, user_id):
        raise CommandProblem(404, "STAFF_ACCOUNT_NOT_FOUND")
    return account


async def _keep_effective_admin(db: Db, account: User) -> None:
    global_grant = select(UserRole.id).where(
        UserRole.user_id == account.id,
        UserRole.role_code == RoleCode.SUPER_ADMIN,
        UserRole.revoked_at.is_(None),
    )
    if not await db.scalar(global_grant):
        return
    other = await db.scalar(
        select(User.id)
        .join(UserRole, UserRole.user_id == User.id)
        .join(MfaCredential, MfaCredential.staff_id == User.id)
        .join(StaffCredential, StaffCredential.staff_id == User.id)
        .where(
            User.id != account.id,
            User.status == "ACTIVE",
            UserRole.revoked_at.is_(None),
            UserRole.role_code == RoleCode.SUPER_ADMIN,
            MfaCredential.verified_at.is_not(None),
            StaffCredential.password_hash.startswith("$argon2"),
        )
        .limit(1)
    )
    if not other:
        raise CommandProblem(409, "LAST_EFFECTIVE_SUPER_ADMIN")


def _event(db: Db, actor: Actor, key: UUID, action: str, target: UUID, reason: str, **facts):
    record_event(
        db,
        action=f"staff.admin.{action}",
        outcome="SUCCESS",
        target_type="user",
        target_id=target,
        actor_user_id=actor.user_id,
        request_id=key,
        facts={"reason": reason, **facts},
    )


async def _offer(db: Db, result: AccountChange, code: str) -> EnrollmentOffer:
    credential = await db.get(StaffCredential, result.user_id, populate_existing=True)
    expires = enrollment_expiry(credential, code) if credential else None
    return EnrollmentOffer(
        **result.model_dump(), enrollment_code=code if expires else None, expires_at=expires
    )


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
    db: Db,
    actor: Actor,
    after: UUID | None = None,
    limit: Limit = 25,
    q: Annotated[str | None, Query(min_length=2, max_length=64)] = None,
    sort_by: Literal["display_name", "login_name", "employee_code", "status"] | None = None,
    direction: Literal["asc", "desc"] = "asc",
    offset: Annotated[int, Query(ge=0, le=1000000)] = 0,
    account_status: Annotated[str | None, Query(max_length=32)] = None,
) -> AccountPage:
    await _authorize(db, actor, PermissionCode.PLATFORM_USERS)
    query = (
        select(StaffProfile, User.status, MfaCredential.staff_id.is_not(None))
        .join(User, User.id == StaffProfile.user_id)
        .outerjoin(MfaCredential, MfaCredential.staff_id == StaffProfile.user_id)
    )
    if q:
        query = query.where(
            or_(
                StaffProfile.login_name.icontains(q, autoescape=True),
                StaffProfile.employee_code.icontains(q, autoescape=True),
                StaffProfile.display_name.icontains(q, autoescape=True),
            )
        )
    if account_status:
        query = query.where(User.status == account_status)
    if sort_by or offset:
        if after:
            raise CommandProblem(422, "PAGINATION_MODE_CONFLICT")
        col = {
            "display_name": StaffProfile.display_name,
            "login_name": StaffProfile.login_name,
            "employee_code": StaffProfile.employee_code,
            "status": User.status,
        }[sort_by or "display_name"]
        query = query.order_by(
            (col.asc() if direction == "asc" else col.desc()).nulls_last(), StaffProfile.user_id
        ).offset(offset)
    else:
        if after:
            query = query.where(StaffProfile.user_id > after)
        query = query.order_by(StaffProfile.user_id)
    rows = (await db.execute(query.limit(limit + 1))).all()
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
    await _authorize(db, actor, PermissionCode.PLATFORM_ROLES, write=True)

    async def execute() -> GrantView:
        await _account(db, user_id)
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
        _event(
            db,
            actor,
            key,
            "grant",
            user_id,
            body.reason,
            role=body.role,
            assignment_id=str(grant.id),
            scoped_store=str(body.store_id),
        )
        return GrantView(
            id=grant.id,
            role_code=grant.role_code,
            store_id=grant.store_id,
            permissions=(await _permissions(db)).get(grant.role_code, []),
        )

    return await commit_command(
        db, actor.user_id, key, f"staff:assignment:{user_id}", body, GrantView, execute
    )


@router.post("", status_code=201)
async def provision(body: Provision, key: RequestId, db: Db, actor: Actor) -> EnrollmentOffer:
    await _authorize(db, actor, PermissionCode.PLATFORM_USERS, write=True)
    await _authorize(db, actor, PermissionCode.PLATFORM_ROLES)
    code = enrollment_code(actor.user_id, key, "provision")

    async def execute():
        if not await is_active_store(db, body.store_id):
            raise CommandProblem(404, "STORE_NOT_FOUND")
        try:
            async with db.begin_nested():
                created = await provision_staff(
                    db,
                    login_name=body.login_name,
                    employee_code=body.employee_code,
                    display_name=body.display_name,
                    password="",
                    role=RoleCode(body.role),
                    store_id=body.store_id,
                    enrollment_hash=enrollment_hash(code, body.role == "MANAGER"),
                    granted_by_id=actor.user_id,
                    request_id=key,
                )
        except IntegrityError as error:
            raise CommandProblem(409, "STAFF_IDENTITY_EXISTS") from error
        except ValueError as error:
            raise CommandProblem(422, "STAFF_IDENTITY_INVALID") from error
        _event(
            db,
            actor,
            key,
            "provision",
            created.user_id,
            body.reason,
            role=body.role,
            scoped_store=str(body.store_id),
        )
        return AccountChange(user_id=created.user_id, status="ACTIVE")

    result = await commit_command(
        db, actor.user_id, key, "staff:provision", body, AccountChange, execute
    )
    return await _offer(db, result, code)


@router.post("/{user_id}/credential-reset")
async def reset_credential(
    user_id: UUID, body: CredentialRequest, key: RequestId, db: Db, actor: Actor
) -> EnrollmentOffer:
    await _authorize(db, actor, PermissionCode.PLATFORM_USERS, write=True)
    code = enrollment_code(actor.user_id, key, f"reset/{user_id}")

    async def execute():
        account = await _account(db, user_id)
        if account.status != "ACTIVE":
            raise CommandProblem(409, "STAFF_ACCOUNT_INACTIVE")
        await _keep_effective_admin(db, account)
        credential = await db.get(StaffCredential, user_id)
        if not credential:
            raise CommandProblem(404, "STAFF_CREDENTIAL_NOT_FOUND")
        credential.password_hash = enrollment_hash(code, body.enroll_mfa)
        credential.changed_at = datetime.now(UTC)
        count = await revoke_staff_sessions(db, user_id)
        _event(db, actor, key, "credential_reset", user_id, body.reason)
        return AccountChange(user_id=user_id, status=account.status, sessions_revoked=count)

    result = await commit_command(
        db, actor.user_id, key, f"staff:credential:{user_id}", body, AccountChange, execute
    )
    return await _offer(db, result, code)


@router.post("/{user_id}/status")
async def set_status(
    user_id: UUID, body: StatusRequest, key: RequestId, db: Db, actor: Actor
) -> AccountChange:
    await _authorize(db, actor, PermissionCode.PLATFORM_USERS, write=True)

    async def execute():
        account = await _account(db, user_id)
        if account.status != body.expected_status or account.status == body.status:
            raise CommandProblem(409, "STAFF_STATUS_CHANGED")
        if body.status == "DISABLED":
            await _keep_effective_admin(db, account)
        account.status = body.status
        count = await revoke_staff_sessions(db, user_id)
        credential = await db.get(StaffCredential, user_id)
        if body.status == "DISABLED" and credential and credential.password_hash.startswith(PREFIX):
            credential.changed_at = datetime.fromtimestamp(0, UTC)
        _event(db, actor, key, "status", user_id, body.reason, status=body.status)
        return AccountChange(user_id=user_id, status=body.status, sessions_revoked=count)

    return await commit_command(
        db, actor.user_id, key, f"staff:status:{user_id}", body, AccountChange, execute
    )


@router.post("/{user_id}/revoke-sessions")
async def terminate_sessions(
    user_id: UUID, body: StaffDecision, key: RequestId, db: Db, actor: Actor
) -> AccountChange:
    await _authorize(db, actor, PermissionCode.PLATFORM_USERS, write=True)

    async def execute():
        account = await _account(db, user_id)
        count = await revoke_staff_sessions(db, user_id)
        _event(db, actor, key, "sessions_revoked", user_id, body.reason)
        return AccountChange(user_id=user_id, status=account.status, sessions_revoked=count)

    return await commit_command(
        db, actor.user_id, key, f"staff:sessions:{user_id}", body, AccountChange, execute
    )


@router.post("/{user_id}/roles/{assignment_id}/revoke")
async def revoke_assignment(
    user_id: UUID, assignment_id: UUID, body: StaffDecision, key: RequestId, db: Db, actor: Actor
) -> AccountChange:
    await _authorize(db, actor, PermissionCode.PLATFORM_ROLES, write=True)

    async def execute():
        account = await _account(db, user_id)
        grant = await db.get(UserRole, assignment_id)
        if not grant or grant.user_id != user_id:
            raise CommandProblem(404, "STAFF_ASSIGNMENT_NOT_FOUND")
        if grant.revoked_at:
            raise CommandProblem(409, "STAFF_ASSIGNMENT_REVOKED")
        if grant.role_code == RoleCode.SUPER_ADMIN:
            await _keep_effective_admin(db, account)
        await revoke_role(db, assignment_id, revoked_by_id=actor.user_id)
        count = await revoke_staff_sessions(db, user_id)
        _event(
            db,
            actor,
            key,
            "revoke_grant",
            user_id,
            body.reason,
            role=grant.role_code,
            assignment_id=str(assignment_id),
        )
        return AccountChange(user_id=user_id, status=account.status, sessions_revoked=count)

    return await commit_command(
        db,
        actor.user_id,
        key,
        f"staff:revoke:{user_id}:{assignment_id}",
        body,
        AccountChange,
        execute,
    )


class StaffEvent(BaseModel):
    id: UUID
    action: str
    occurred_at: datetime
    actor_user_id: UUID | None
    request_id: UUID
    reason: str | None


@router.get("/{user_id}/history")
async def staff_history(user_id: UUID, db: Db, actor: Actor, limit: Limit = 25) -> list[StaffEvent]:
    await _authorize(db, actor, PermissionCode.PLATFORM_USERS)
    if not await db.get(StaffProfile, user_id):
        raise CommandProblem(404, "STAFF_ACCOUNT_NOT_FOUND")
    records = await db.scalars(
        select(AuditEvent)
        .where(
            AuditEvent.target_type == "user",
            AuditEvent.target_id == user_id,
            AuditEvent.action.startswith("staff.admin."),
        )
        .order_by(AuditEvent.occurred_at.desc(), AuditEvent.id)
        .limit(limit)
    )
    return [
        StaffEvent(
            id=row.id,
            action=row.action,
            occurred_at=row.occurred_at,
            actor_user_id=row.actor_user_id,
            request_id=row.request_id,
            reason=row.facts.get("reason"),
        )
        for row in records
    ]
