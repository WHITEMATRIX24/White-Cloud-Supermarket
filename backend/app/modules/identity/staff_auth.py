from asyncio import to_thread
from datetime import UTC, datetime

from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession

from app.modules.audit.service import record_event
from app.modules.identity.models import Role, User, UserRole
from app.modules.identity.sessions import SessionTokens, start_session
from app.modules.identity.staff_models import MfaCredential, StaffCredential, StaffProfile
from app.modules.identity.staff_secrets import normalize_login, verify_password, verify_totp


class StaffMfaRequired(Exception):
    """Raised when credentials pass for an MFA-required role and no OTP was supplied."""


async def login_staff(
    db: AsyncSession, login_name: str, password: str, totp_code: str | None
) -> SessionTokens | None:
    user = await db.scalar(
        select(User)
        .join(StaffProfile, StaffProfile.user_id == User.id)
        .where(StaffProfile.login_name == normalize_login(login_name))
        .with_for_update(of=User)
    )
    credential = await db.get(StaffCredential, user.id, populate_existing=True) if user else None
    password_hash = (
        credential.password_hash
        if credential and credential.password_hash.startswith("$argon2")
        else None
    )
    verified = await to_thread(verify_password, password, password_hash)
    if user is None:
        return None

    if not verified or user.status != "ACTIVE":
        _record_denied_login(db, user)
        return None
    roles = await db.scalars(
        select(Role.requires_mfa)
        .join(UserRole, UserRole.role_code == Role.code)
        .where(UserRole.user_id == user.id, UserRole.revoked_at.is_(None))
    )
    mfa_requirements = roles.all()
    if not mfa_requirements:
        _record_denied_login(db, user)
        return None

    now = datetime.now(UTC)
    mfa_verified_at = None
    if any(mfa_requirements):
        credential = await db.get(MfaCredential, user.id, populate_existing=True)
        if credential is None:
            _record_denied_login(db, user)
            return None
        if totp_code is None:
            raise StaffMfaRequired()
        step = verify_totp(credential.encrypted_secret, totp_code, now, credential.last_time_step)
        if step is None:
            _record_denied_login(db, user)
            return None
        credential.last_time_step = step
        credential.verified_at = credential.verified_at or now
        mfa_verified_at = now

    return await start_session(db, user.id, "STAFF", now, mfa_verified_at=mfa_verified_at)


def _record_denied_login(db: AsyncSession, user: User) -> None:
    record_event(db, action="staff.login", outcome="DENIED", target_type="user", target_id=user.id)
