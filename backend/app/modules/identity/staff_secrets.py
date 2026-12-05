import re
from datetime import datetime
from hmac import compare_digest
from secrets import token_urlsafe

from argon2 import PasswordHasher
from argon2.exceptions import InvalidHashError, VerificationError
from cryptography.fernet import Fernet, InvalidToken
from pyotp import TOTP

from app.core.config import settings

LOGIN_PATTERN = r"[a-z0-9][a-z0-9._-]{2,63}"
_password_hasher = PasswordHasher(time_cost=2, memory_cost=19456, parallelism=1)
_dummy_hash = _password_hasher.hash(token_urlsafe(32))


def normalize_login(login_name: str) -> str:
    return login_name.strip().lower()


def hash_password(password: str) -> str:
    if not 15 <= len(password) <= 256:
        raise ValueError("Staff passwords must contain 15 to 256 characters")
    return _password_hasher.hash(password)


def verify_password(password: str, password_hash: str | None) -> bool:
    try:
        verified = _password_hasher.verify(password_hash or _dummy_hash, password)
    except (InvalidHashError, VerificationError):
        return False
    return password_hash is not None and verified


def encrypt_mfa_secret(secret: str) -> bytes:
    return _mfa_cipher().encrypt(secret.encode("ascii"))


def _mfa_cipher() -> Fernet:
    key = settings.staff_mfa_encryption_key
    if key is None or not key.get_secret_value():
        raise ValueError(
            "Configure STAFF_MFA_ENCRYPTION_KEY before enrolling a staff authenticator"
        )
    return Fernet(key.get_secret_value().encode("ascii"))


def verify_totp(
    encrypted_secret: bytes, code: str, now: datetime, last_time_step: int | None
) -> int | None:
    if re.fullmatch(r"[0-9]{6}", code) is None:
        return None
    try:
        secret = _mfa_cipher().decrypt(encrypted_secret).decode("ascii")
    except (InvalidToken, ValueError):
        return None
    totp = TOTP(secret)
    current_step = int(now.timestamp()) // totp.interval
    for step in (current_step, current_step - 1, current_step + 1):
        if compare_digest(totp.generate_otp(step), code):
            return step if last_time_step is None or step > last_time_step else None
    return None
