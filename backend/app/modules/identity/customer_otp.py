from datetime import UTC, datetime, timedelta
from hashlib import sha256
from hmac import compare_digest, digest
from secrets import randbelow
from typing import Protocol
from uuid import UUID, uuid4

from sqlalchemy import func, select, update
from sqlalchemy.ext.asyncio import AsyncSession

from app.core.config import settings
from app.modules.identity.assignments import grant_role
from app.modules.identity.authorization import RoleCode
from app.modules.identity.customer_models import CustomerOtpChallenge, CustomerProfile
from app.modules.identity.models import User
from app.modules.identity.sessions import SessionTokens, start_session

MAX_ATTEMPTS = 5
OTP_LIFETIME = timedelta(minutes=5)


class OtpDeliveryError(Exception):
    pass


class OtpSender(Protocol):
    async def send_code(self, *, phone_e164: str, code: str, message_id: UUID) -> None:
        """Deliver a code once per message ID or raise OtpDeliveryError."""


def get_otp_sender() -> OtpSender | None:
    from app.modules.notifications.providers import otp_sender

    return otp_sender(settings.msg91_login_otp_template)


def otp_secret() -> bytes | None:
    configured = settings.customer_otp_secret
    value = configured.get_secret_value().encode() if configured is not None else b""
    return value if len(value) >= 32 else None


def _code_digest(secret: bytes, challenge_id: UUID, code: str) -> str:
    return digest(secret, challenge_id.bytes + code.encode("ascii"), sha256).hex()


async def _lock_phone(db: AsyncSession, phone_e164: str) -> None:
    lock_bytes = sha256(f"customer-otp:{phone_e164}".encode()).digest()[:8]
    await db.execute(
        select(func.pg_advisory_xact_lock(int.from_bytes(lock_bytes, "big", signed=True)))
    )


async def create_challenge(
    db: AsyncSession, phone_e164: str, secret: bytes
) -> tuple[CustomerOtpChallenge, str]:
    await _lock_phone(db, phone_e164)
    now = datetime.now(UTC)
    await db.execute(
        update(CustomerOtpChallenge)
        .where(
            CustomerOtpChallenge.phone_e164 == phone_e164,
            CustomerOtpChallenge.superseded_at.is_(None),
            CustomerOtpChallenge.consumed_at.is_(None),
        )
        .values(superseded_at=now)
    )
    challenge_id = uuid4()
    code = f"{randbelow(1_000_000):06d}"
    challenge = CustomerOtpChallenge(
        id=challenge_id,
        phone_e164=phone_e164,
        code_digest=_code_digest(secret, challenge_id, code),
        expires_at=now + OTP_LIFETIME,
    )
    db.add(challenge)
    return challenge, code


async def mark_sent(db: AsyncSession, challenge_id: UUID) -> bool:
    now = datetime.now(UTC)
    result = await db.scalar(
        update(CustomerOtpChallenge)
        .where(
            CustomerOtpChallenge.id == challenge_id,
            CustomerOtpChallenge.superseded_at.is_(None),
            CustomerOtpChallenge.expires_at > now,
            CustomerOtpChallenge.sent_at.is_(None),
        )
        .values(sent_at=now)
        .returning(CustomerOtpChallenge.id)
    )
    return result is not None


async def verify_challenge(
    db: AsyncSession, challenge_id: UUID, code: str, secret: bytes
) -> SessionTokens | None:
    phone_e164 = await db.scalar(
        select(CustomerOtpChallenge.phone_e164).where(CustomerOtpChallenge.id == challenge_id)
    )
    if phone_e164 is None:
        return None
    await _lock_phone(db, phone_e164)
    challenge = await db.get(CustomerOtpChallenge, challenge_id, populate_existing=True)
    now = datetime.now(UTC)
    if (
        challenge is None
        or challenge.sent_at is None
        or challenge.superseded_at is not None
        or challenge.consumed_at is not None
        or challenge.expires_at <= now
        or challenge.failed_attempts >= MAX_ATTEMPTS
    ):
        return None
    if not compare_digest(challenge.code_digest, _code_digest(secret, challenge_id, code)):
        challenge.failed_attempts += 1
        return None

    challenge.consumed_at = now
    user = await db.scalar(
        select(User)
        .join(CustomerProfile, CustomerProfile.user_id == User.id)
        .where(CustomerProfile.phone_e164 == phone_e164)
        .with_for_update(of=User)
    )
    if user is None:
        user = User(account_type="CUSTOMER")
        db.add(user)
        await db.flush()
        db.add(CustomerProfile(user_id=user.id, phone_e164=phone_e164, phone_verified_at=now))
        await grant_role(db, user_id=user.id, role=RoleCode.CUSTOMER, request_id=challenge_id)
    elif user.status != "ACTIVE":
        return None
    return await start_session(db, user.id, "CUSTOMER", now)
