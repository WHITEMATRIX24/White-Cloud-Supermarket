import argparse
import asyncio
import re
import sys
from dataclasses import dataclass
from getpass import getpass
from uuid import UUID, uuid4

from pyotp import TOTP, random_base32
from sqlalchemy.exc import IntegrityError
from sqlalchemy.ext.asyncio import AsyncSession

from app.core.config import settings
from app.db.session import SessionFactory, engine
from app.modules.identity.assignments import grant_role
from app.modules.identity.authorization import RoleCode
from app.modules.identity.models import Role, User
from app.modules.identity.staff_models import MfaCredential, StaffCredential, StaffProfile
from app.modules.identity.staff_secrets import (
    LOGIN_PATTERN,
    encrypt_mfa_secret,
    hash_password,
    normalize_login,
)
from app.modules.platform import models as _platform_models  # noqa: F401


@dataclass(frozen=True)
class StaffEnrollment:
    user_id: UUID
    authenticator_uri: str | None


async def provision_staff(
    session: AsyncSession,
    *,
    login_name: str,
    employee_code: str,
    display_name: str,
    password: str,
    role: RoleCode,
    store_id: UUID | None = None,
    enrollment_hash: str | None = None,
    granted_by_id: UUID | None = None,
    request_id: UUID | None = None,
) -> StaffEnrollment:
    """Create a staff identity through a trusted operator, inside the caller's transaction."""
    login_name = normalize_login(login_name)
    employee_code = employee_code.strip().upper()
    display_name = display_name.strip()
    if re.fullmatch(LOGIN_PATTERN, login_name) is None:
        raise ValueError(
            "Use 3 to 64 lowercase letters, digits, dots, underscores or hyphens for login"
        )
    if not 1 <= len(employee_code) <= 64 or not 1 <= len(display_name) <= 120:
        raise ValueError("Employee code and display name are required")
    role_record = await session.get(Role, role)
    if role_record is None or role == RoleCode.CUSTOMER:
        raise ValueError("Choose an operational staff role or Super Admin")

    password_hash = enrollment_hash or await asyncio.to_thread(hash_password, password)
    secret = random_base32() if role_record.requires_mfa and enrollment_hash is None else None
    encrypted_secret = encrypt_mfa_secret(secret) if secret is not None else None

    user = User(account_type="STAFF")
    session.add(user)
    await session.flush()
    session.add(
        StaffProfile(
            user_id=user.id,
            login_name=login_name,
            employee_code=employee_code,
            display_name=display_name,
        )
    )
    await session.flush()
    session.add(StaffCredential(staff_id=user.id, password_hash=password_hash))
    if encrypted_secret is not None:
        session.add(MfaCredential(staff_id=user.id, encrypted_secret=encrypted_secret))

    await grant_role(
        session,
        user_id=user.id,
        role=role,
        store_id=store_id,
        request_id=request_id or uuid4(),
        granted_by_id=granted_by_id,
    )
    uri = (
        TOTP(secret).provisioning_uri(login_name, issuer_name=settings.app_name) if secret else None
    )
    return StaffEnrollment(user.id, uri)


async def _provision_from_cli(args: argparse.Namespace, password: str) -> StaffEnrollment:
    try:
        async with SessionFactory.begin() as session:
            return await provision_staff(
                session,
                login_name=args.login,
                employee_code=args.employee_code,
                display_name=args.display_name,
                role=RoleCode(args.role),
                store_id=args.store_id,
                password=password,
            )
    finally:
        await engine.dispose()


def main() -> None:
    parser = argparse.ArgumentParser(description="Create a staff account from a trusted terminal")
    parser.add_argument("--login", required=True)
    parser.add_argument("--employee-code", required=True)
    parser.add_argument("--display-name", required=True)
    parser.add_argument(
        "--role",
        choices=[role.value for role in RoleCode if role != RoleCode.CUSTOMER],
        required=True,
    )
    parser.add_argument("--store-id", type=UUID)
    args = parser.parse_args()
    if not sys.stdin.isatty() or not sys.stdout.isatty():
        parser.error("Interactive input and output are required")
    password = getpass("Staff password: ")
    if password != getpass("Confirm staff password: "):
        parser.error("Passwords do not match")
    try:
        enrollment = asyncio.run(_provision_from_cli(args, password))
    except IntegrityError:
        parser.error("Login name, employee code, or store assignment conflicts with existing data")
    except ValueError as error:
        parser.error(str(error))
    print(f"Staff account created. User ID: {enrollment.user_id}")
    if enrollment.authenticator_uri is not None:
        print("Use this URI to enroll the staff member's authenticator. Treat it as a credential.")
        print(enrollment.authenticator_uri)


if __name__ == "__main__":
    main()
