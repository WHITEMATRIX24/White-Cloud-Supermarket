from asyncio import to_thread
from datetime import UTC, datetime, timedelta
from hashlib import sha256
from hmac import compare_digest, digest
from uuid import UUID

from pyotp import TOTP, random_base32
from sqlalchemy import select, update
from sqlalchemy.ext.asyncio import AsyncSession

from app.core.config import settings
from app.modules.audit.service import record_event
from app.modules.identity.models import Role, User, UserRole
from app.modules.identity.staff_models import (
    AuthSession,
    MfaCredential,
    StaffCredential,
    StaffProfile,
)
from app.modules.identity.staff_secrets import encrypt_mfa_secret, hash_password, normalize_login

PREFIX = "enrollment$"
VALID_FOR = timedelta(minutes=15)


def enrollment_code(actor: UUID, key: UUID, operation: str) -> str:
    secret = settings.staff_mfa_encryption_key
    if not secret:
        raise ValueError("Staff enrollment is unavailable")
    return digest(
        secret.get_secret_value().encode(),
        f"staff-enrollment-v1/{actor}/{key}/{operation}".encode(),
        "sha256",
    ).hex()


def enrollment_hash(code: str, enroll_mfa: bool) -> str:
    return PREFIX + ("mfa$" if enroll_mfa else "") + sha256(code.encode()).hexdigest()


def enrollment_expiry(credential: StaffCredential, code: str) -> datetime | None:
    stored = credential.password_hash
    expires = credential.changed_at + VALID_FOR
    if (
        stored.startswith(PREFIX)
        and expires > datetime.now(UTC)
        and compare_digest(stored.split("$")[-1], sha256(code.encode()).hexdigest())
    ):
        return expires
    return None


async def revoke_staff_sessions(db: AsyncSession, staff_id: UUID) -> int:
    result = await db.execute(
        update(AuthSession)
        .where(AuthSession.user_id == staff_id, AuthSession.revoked_at.is_(None))
        .values(revoked_at=datetime.now(UTC))
        .returning(AuthSession.id)
    )
    return len(result.all())


async def redeem(
    db: AsyncSession, login: str, code: str, password: str
) -> tuple[UUID, str | None] | None:
    user = await db.scalar(
        select(User)
        .join(StaffProfile, StaffProfile.user_id == User.id)
        .where(StaffProfile.login_name == normalize_login(login))
        .with_for_update(of=User)
    )
    if not user or user.status != "ACTIVE":
        return None
    credential = await db.get(StaffCredential, user.id, populate_existing=True)
    if not credential or enrollment_expiry(credential, code) is None:
        return None
    wants_mfa = credential.password_hash.startswith(PREFIX + "mfa$")
    requires_mfa = await db.scalar(
        select(Role.code)
        .join(UserRole, UserRole.role_code == Role.code)
        .where(UserRole.user_id == user.id, UserRole.revoked_at.is_(None), Role.requires_mfa)
        .limit(1)
    )
    uri = None
    mfa = await db.get(MfaCredential, user.id)
    if (wants_mfa or requires_mfa) and (mfa is None or mfa.verified_at is None):
        secret = random_base32()
        encrypted = encrypt_mfa_secret(secret)
        if mfa is None:
            db.add(MfaCredential(staff_id=user.id, encrypted_secret=encrypted))
        else:
            mfa.encrypted_secret = encrypted
        uri = TOTP(secret).provisioning_uri(normalize_login(login), issuer_name=settings.app_name)
    credential.password_hash = await to_thread(hash_password, password)
    credential.changed_at = datetime.now(UTC)
    record_event(
        db,
        action="staff.enrollment.redeem",
        outcome="SUCCESS",
        target_type="user",
        target_id=user.id,
        actor_user_id=user.id,
    )
    return user.id, uri
