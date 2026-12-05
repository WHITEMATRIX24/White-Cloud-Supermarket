from datetime import datetime
from typing import Annotated
from uuid import UUID

from fastapi import APIRouter, Depends, HTTPException, Request, Response, status
from fastapi.security import HTTPAuthorizationCredentials, HTTPBearer
from pydantic import BaseModel, Field, SecretStr
from redis.exceptions import RedisError
from sqlalchemy.ext.asyncio import AsyncSession

from app.db.session import get_db_session
from app.modules.identity.authorization import ActorContext
from app.modules.identity.customer_otp import (
    OTP_LIFETIME,
    OtpDeliveryError,
    OtpSender,
    create_challenge,
    get_otp_sender,
    mark_sent,
    otp_secret,
    verify_challenge,
)
from app.modules.identity.login_limits import allow_attempts, login_redis
from app.modules.identity.router import (
    AUTH_BODY_ERRORS,
    AUTH_SESSION_ERRORS,
    AuthProblem,
    AuthRoute,
)
from app.modules.identity.sessions import (
    TOKEN_LENGTH,
    SessionTokens,
    resolve_actor,
    revoke_session,
    rotate_tokens,
)

router = APIRouter(
    prefix="/customer/auth",
    tags=["customer authentication"],
    route_class=AuthRoute,
    responses=AUTH_SESSION_ERRORS,
)
_session = Annotated[AsyncSession, Depends(get_db_session)]
_bearer = Annotated[HTTPAuthorizationCredentials | None, Depends(HTTPBearer(auto_error=False))]


class OtpRequest(BaseModel):
    phone_e164: str = Field(pattern=r"^\+[1-9][0-9]{7,14}$")


class OtpChallengeResponse(BaseModel):
    challenge_id: UUID
    expires_at: datetime


class OtpConfirmation(BaseModel):
    challenge_id: UUID
    code: str = Field(pattern=r"^[0-9]{6}$")


class CustomerRefresh(BaseModel):
    refresh_token: SecretStr = Field(min_length=TOKEN_LENGTH, max_length=TOKEN_LENGTH)


class CustomerIdentity(BaseModel):
    user_id: UUID


def _unauthenticated() -> HTTPException:
    return HTTPException(
        status_code=401,
        detail="Invalid customer credential or session",
        headers={"WWW-Authenticate": "Bearer", "Cache-Control": "no-store"},
    )


async def get_customer_actor(db: _session, credentials: _bearer) -> ActorContext:
    if credentials is None:
        raise _unauthenticated()
    actor = await resolve_actor(db, credentials.credentials, "CUSTOMER")
    if actor is None:
        raise _unauthenticated()
    return actor


@router.post(
    "/otp",
    status_code=status.HTTP_202_ACCEPTED,
    responses=AUTH_BODY_ERRORS
    | {
        409: {"model": AuthProblem, "description": "Code request expired or was replaced"},
        429: {"model": AuthProblem, "description": "Too many code requests"},
        503: {"model": AuthProblem, "description": "SMS delivery or throttling unavailable"},
    },
)
async def request_otp(
    payload: OtpRequest,
    request: Request,
    response: Response,
    db: _session,
    sender: Annotated[OtpSender | None, Depends(get_otp_sender)],
) -> OtpChallengeResponse:
    secret = otp_secret()
    if sender is None or secret is None:
        raise HTTPException(status_code=503, detail="Customer SMS delivery is unavailable")
    source = request.client.host if request.client else "unknown"
    window_seconds = int(OTP_LIFETIME.total_seconds())
    try:
        allowed = await allow_attempts(
            login_redis,
            "customer-otp",
            (("source", source, 20), ("phone", payload.phone_e164, 3)),
            window_seconds,
        )
    except RedisError as error:
        raise HTTPException(
            status_code=503, detail="Customer sign-in is temporarily unavailable"
        ) from error
    if not allowed:
        raise HTTPException(
            status_code=429,
            detail="Too many code requests",
            headers={"Retry-After": str(window_seconds)},
        )

    async with db.begin():
        challenge, code = await create_challenge(db, payload.phone_e164, secret)
        challenge_id, expires_at = challenge.id, challenge.expires_at
    try:
        await sender.send_code(phone_e164=payload.phone_e164, code=code, message_id=challenge_id)
    except OtpDeliveryError as error:
        raise HTTPException(
            status_code=503, detail="Customer SMS delivery is unavailable"
        ) from error
    async with db.begin():
        sent = await mark_sent(db, challenge_id)
    if not sent:
        raise HTTPException(status_code=409, detail="Code request expired or was replaced")
    response.headers["Cache-Control"] = "no-store"
    return OtpChallengeResponse(challenge_id=challenge_id, expires_at=expires_at)


@router.post(
    "/otp/confirm",
    responses=AUTH_BODY_ERRORS
    | {
        503: {"model": AuthProblem, "description": "Customer sign-in unavailable"},
    },
)
async def confirm_otp(payload: OtpConfirmation, response: Response, db: _session) -> SessionTokens:
    secret = otp_secret()
    if secret is None:
        raise HTTPException(status_code=503, detail="Customer sign-in is temporarily unavailable")
    async with db.begin():
        tokens = await verify_challenge(db, payload.challenge_id, payload.code, secret)
    if tokens is None:
        raise _unauthenticated()
    response.headers["Cache-Control"] = "no-store"
    return tokens


@router.post("/refresh", responses=AUTH_BODY_ERRORS)
async def refresh(payload: CustomerRefresh, response: Response, db: _session) -> SessionTokens:
    async with db.begin():
        tokens = await rotate_tokens(db, payload.refresh_token.get_secret_value(), "CUSTOMER")
    if tokens is None:
        raise _unauthenticated()
    response.headers["Cache-Control"] = "no-store"
    return tokens


@router.post("/logout", status_code=status.HTTP_204_NO_CONTENT)
async def logout(db: _session, credentials: _bearer) -> None:
    if credentials is None:
        raise _unauthenticated()
    async with db.begin():
        await revoke_session(db, credentials.credentials, "CUSTOMER")


@router.get("/me")
async def who_am_i(actor: Annotated[ActorContext, Depends(get_customer_actor)]) -> CustomerIdentity:
    return CustomerIdentity(user_id=actor.user_id)
