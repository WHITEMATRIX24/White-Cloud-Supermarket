from dataclasses import dataclass
from datetime import UTC, datetime, timedelta
from hashlib import sha256
from secrets import token_urlsafe
from typing import Literal
from uuid import UUID, uuid4

from sqlalchemy import select, update
from sqlalchemy.ext.asyncio import AsyncSession

from app.core.config import settings
from app.modules.audit.service import record_event
from app.modules.identity.authorization import ActorContext
from app.modules.identity.models import User
from app.modules.identity.staff_models import AuthSession, RefreshToken

TOKEN_LENGTH = 43
AccountType = Literal["CUSTOMER", "STAFF"]


@dataclass(frozen=True)
class SessionTokens:
    access_token: str
    refresh_token: str
    access_expires_at: datetime
    refresh_expires_at: datetime
    token_type: Literal["Bearer"] = "Bearer"


def _token_hash(token: str) -> str:
    return sha256(token.encode()).hexdigest()


def _issue_tokens(session: AuthSession, now: datetime) -> SessionTokens:
    access_token = token_urlsafe(32)
    refresh_token = token_urlsafe(32)
    session.access_token_hash = _token_hash(access_token)
    session.access_expires_at = min(
        now + timedelta(minutes=settings.access_token_ttl_minutes), session.expires_at
    )
    return SessionTokens(access_token, refresh_token, session.access_expires_at, session.expires_at)


async def start_session(
    db: AsyncSession,
    user_id: UUID,
    account_type: AccountType,
    now: datetime,
    *,
    mfa_verified_at: datetime | None = None,
) -> SessionTokens:
    session = AuthSession(
        id=uuid4(),
        user_id=user_id,
        expires_at=now + timedelta(days=settings.refresh_token_ttl_days),
        mfa_verified_at=mfa_verified_at,
    )
    db.add(session)
    tokens = _issue_tokens(session, now)
    await db.flush()
    db.add(RefreshToken(session_id=session.id, token_hash=_token_hash(tokens.refresh_token)))
    record_event(
        db,
        action=f"{account_type.lower()}.login",
        outcome="SUCCESS",
        target_type="auth_session",
        target_id=session.id,
        actor_user_id=user_id,
        facts={"mfa_verified": mfa_verified_at is not None},
    )
    return tokens


async def rotate_tokens(
    db: AsyncSession, refresh_token: str, account_type: AccountType
) -> SessionTokens | None:
    digest = _token_hash(refresh_token)
    session_id = (
        select(RefreshToken.session_id).where(RefreshToken.token_hash == digest).scalar_subquery()
    )
    session = await db.scalar(
        select(AuthSession)
        .join(User, User.id == AuthSession.user_id)
        .where(
            AuthSession.id == session_id, User.account_type == account_type, User.status == "ACTIVE"
        )
        .with_for_update(of=AuthSession)
        .execution_options(populate_existing=True)
    )
    now = datetime.now(UTC)
    if session is None or session.revoked_at is not None or session.expires_at <= now:
        return None

    predecessor = await db.get(RefreshToken, digest, populate_existing=True)
    if predecessor is None:
        return None
    if predecessor.used_at is not None:
        session.revoked_at = now
        record_event(
            db,
            action=f"{account_type.lower()}.refresh_replay",
            outcome="DENIED",
            target_type="auth_session",
            target_id=session.id,
            facts={"user_id": str(session.user_id)},
        )
        return None

    predecessor.used_at = now
    tokens = _issue_tokens(session, now)
    db.add(RefreshToken(session_id=session.id, token_hash=_token_hash(tokens.refresh_token)))
    return tokens


async def resolve_actor(
    db: AsyncSession, access_token: str, account_type: AccountType
) -> ActorContext | None:
    if len(access_token) != TOKEN_LENGTH:
        return None
    now = datetime.now(UTC)
    session = await db.scalar(
        select(AuthSession)
        .join(User, User.id == AuthSession.user_id)
        .where(
            AuthSession.access_token_hash == _token_hash(access_token),
            AuthSession.revoked_at.is_(None),
            AuthSession.access_expires_at > now,
            AuthSession.expires_at > now,
            User.account_type == account_type,
            User.status == "ACTIVE",
        )
        .execution_options(populate_existing=True)
    )
    if session is None:
        return None
    return ActorContext(
        session.user_id, mfa_verified=session.mfa_verified_at is not None, session_id=session.id
    )


async def revoke_session(db: AsyncSession, access_token: str, account_type: AccountType) -> None:
    if len(access_token) != TOKEN_LENGTH:
        return
    result = await db.execute(
        update(AuthSession)
        .where(
            AuthSession.access_token_hash == _token_hash(access_token),
            AuthSession.revoked_at.is_(None),
            AuthSession.user_id.in_(select(User.id).where(User.account_type == account_type)),
        )
        .values(revoked_at=datetime.now(UTC))
        .returning(AuthSession.id, AuthSession.user_id)
    )
    revoked = result.one_or_none()
    if revoked is not None:
        session_id, user_id = revoked
        record_event(
            db,
            action=f"{account_type.lower()}.logout",
            outcome="SUCCESS",
            target_type="auth_session",
            target_id=session_id,
            actor_user_id=user_id,
        )
