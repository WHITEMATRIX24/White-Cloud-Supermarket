from typing import Annotated
from uuid import UUID

from fastapi import APIRouter, Depends, HTTPException, Request, Response, status
from fastapi.exceptions import RequestValidationError
from fastapi.routing import APIRoute
from fastapi.security import HTTPAuthorizationCredentials, HTTPBearer
from pydantic import BaseModel, Field, SecretStr
from redis.exceptions import RedisError
from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession

from app.db.session import get_db_session
from app.modules.identity.authorization import ActorContext
from app.modules.identity.enrollment import redeem
from app.modules.identity.login_limits import WINDOW_SECONDS, login_attempt_allowed, login_redis
from app.modules.identity.models import Role, UserRole
from app.modules.identity.sessions import (
    TOKEN_LENGTH,
    SessionTokens,
    resolve_actor,
    revoke_session,
    rotate_tokens,
)
from app.modules.identity.staff_auth import StaffMfaRequired, login_staff
from app.modules.identity.staff_models import StaffProfile
from app.modules.identity.staff_secrets import normalize_login
from app.modules.platform.stores import StoreContext, assigned_store_context


class AuthRoute(APIRoute):
    def get_route_handler(self):
        handler = super().get_route_handler()

        async def handle_request(request: Request) -> Response:
            try:
                return await handler(request)
            except RequestValidationError as error:
                raise HTTPException(
                    status_code=422, detail="Invalid authentication request"
                ) from error

        return handle_request


class AuthProblem(BaseModel):
    detail: str


AUTH_BODY_ERRORS = {422: {"model": AuthProblem, "description": "Invalid authentication request"}}
AUTH_SESSION_ERRORS = {401: {"model": AuthProblem, "description": "Invalid credential or session"}}


router = APIRouter(
    prefix="/staff/auth",
    tags=["staff authentication"],
    route_class=AuthRoute,
    responses=AUTH_SESSION_ERRORS,
)
_bearer_scheme = HTTPBearer(auto_error=False)
_DbSession = Annotated[AsyncSession, Depends(get_db_session)]
_BearerCredentials = Annotated[HTTPAuthorizationCredentials | None, Depends(_bearer_scheme)]


class StaffLogin(BaseModel):
    login_name: str = Field(min_length=3, max_length=64)
    password: SecretStr = Field(min_length=1, max_length=256)
    totp_code: SecretStr | None = Field(default=None, min_length=6, max_length=6)


class StaffRefresh(BaseModel):
    refresh_token: SecretStr = Field(min_length=TOKEN_LENGTH, max_length=TOKEN_LENGTH)


class StaffEnrollmentInput(BaseModel):
    login_name: str = Field(min_length=3, max_length=64)
    enrollment_code: SecretStr = Field(min_length=64, max_length=64)
    password: SecretStr = Field(min_length=15, max_length=256)


class StaffEnrollmentResult(BaseModel):
    user_id: UUID
    authenticator_uri: str | None


class AssignedRole(BaseModel):
    role_code: str
    store_id: UUID | None
    store: StoreContext | None = None


class StaffIdentity(BaseModel):
    user_id: UUID
    display_name: str
    mfa_verified: bool
    roles: list[AssignedRole]


def _unauthenticated() -> HTTPException:
    return HTTPException(
        status_code=status.HTTP_401_UNAUTHORIZED,
        detail="Invalid staff credentials or session",
        headers={"WWW-Authenticate": "Bearer", "Cache-Control": "no-store"},
    )


async def get_staff_actor(session: _DbSession, credentials: _BearerCredentials) -> ActorContext:
    if credentials is None:
        raise _unauthenticated()
    actor = await resolve_actor(session, credentials.credentials, "STAFF")
    if actor is None:
        raise _unauthenticated()
    return actor


@router.post(
    "/login",
    responses=AUTH_BODY_ERRORS
    | {
        429: {"model": AuthProblem, "description": "Too many requests"},
        503: {"model": AuthProblem, "description": "Sign-in temporarily unavailable"},
    },
)
async def login(
    payload: StaffLogin, request: Request, response: Response, session: _DbSession
) -> SessionTokens:
    login_name = normalize_login(payload.login_name)
    source = request.client.host if request.client else "unknown"
    try:
        allowed = await login_attempt_allowed(login_redis, source, login_name)
    except RedisError as error:
        raise HTTPException(
            status_code=503, detail="Staff sign-in is temporarily unavailable"
        ) from error
    if not allowed:
        raise HTTPException(
            status_code=status.HTTP_429_TOO_MANY_REQUESTS,
            detail="Too many sign-in attempts",
            headers={"Retry-After": str(WINDOW_SECONDS)},
        )

    code = payload.totp_code.get_secret_value() if payload.totp_code is not None else None
    try:
        async with session.begin():
            tokens = await login_staff(
                session, login_name, payload.password.get_secret_value(), code
            )
    except StaffMfaRequired as error:
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail={"code": "MFA_REQUIRED", "message": "Authenticator code required"},
            headers={"WWW-Authenticate": "Bearer", "Cache-Control": "no-store"},
        ) from error
    if tokens is None:
        raise _unauthenticated()
    response.headers["Cache-Control"] = "no-store"
    return tokens


@router.post("/refresh", responses=AUTH_BODY_ERRORS)
async def refresh(payload: StaffRefresh, response: Response, session: _DbSession) -> SessionTokens:
    async with session.begin():
        tokens = await rotate_tokens(session, payload.refresh_token.get_secret_value(), "STAFF")
    if tokens is None:
        raise _unauthenticated()
    response.headers["Cache-Control"] = "no-store"
    return tokens


@router.post("/enrollment", responses=AUTH_BODY_ERRORS)
async def enroll(
    payload: StaffEnrollmentInput, request: Request, response: Response, session: _DbSession
) -> StaffEnrollmentResult:
    login_name = normalize_login(payload.login_name)
    source = request.client.host if request.client else "unknown"
    try:
        allowed = await login_attempt_allowed(login_redis, source, login_name)
    except RedisError as error:
        raise HTTPException(status_code=503, detail="Staff enrollment unavailable") from error
    if not allowed:
        raise HTTPException(
            status_code=429,
            detail="Too many attempts",
            headers={"Retry-After": str(WINDOW_SECONDS)},
        )
    async with session.begin():
        result = await redeem(
            session,
            login_name,
            payload.enrollment_code.get_secret_value(),
            payload.password.get_secret_value(),
        )
    if result is None:
        raise _unauthenticated()
    response.headers["Cache-Control"] = "private, no-store"
    return StaffEnrollmentResult(user_id=result[0], authenticator_uri=result[1])


@router.post("/logout", status_code=status.HTTP_204_NO_CONTENT)
async def logout(session: _DbSession, credentials: _BearerCredentials) -> None:
    if credentials is None:
        raise _unauthenticated()
    async with session.begin():
        await revoke_session(session, credentials.credentials, "STAFF")


@router.get("/me")
async def who_am_i(
    session: _DbSession,
    response: Response,
    actor: Annotated[ActorContext, Depends(get_staff_actor)],
) -> StaffIdentity:
    profile = await session.get(StaffProfile, actor.user_id)
    if profile is None:
        raise _unauthenticated()
    query = (
        select(UserRole.role_code, UserRole.store_id)
        .join(Role, Role.code == UserRole.role_code)
        .where(UserRole.user_id == actor.user_id, UserRole.revoked_at.is_(None))
        .order_by(UserRole.role_code, UserRole.store_id)
    )
    if not actor.mfa_verified:
        query = query.where(Role.requires_mfa.is_(False))
    grants = (await session.execute(query)).all()
    stores = await assigned_store_context(session, {store for _, store in grants if store})
    roles = [
        AssignedRole(role_code=code, store_id=store, store=stores.get(store) if store else None)
        for code, store in grants
    ]
    response.headers["Cache-Control"] = "no-store"
    return StaffIdentity(
        user_id=actor.user_id,
        display_name=profile.display_name,
        mfa_verified=actor.mfa_verified,
        roles=roles,
    )
