from uuid import uuid4

import pytest
from cryptography.fernet import Fernet
from httpx import AsyncClient
from pydantic import SecretStr
from pyotp import parse_uri
from sqlalchemy.ext.asyncio import AsyncConnection, AsyncSession
from test_staff_auth import PASSWORD, STAFF_AUTH, bearer, seed_staff
from test_staff_auth import client as client

from app.core.config import settings
from app.modules.identity.authorization import RoleCode
from app.modules.platform.models import LegalEntity, Store

DIRECTORY = "/v1/admin/staff"
REASON = "Approved test staffing change"


async def test_staff_enrollment_reset_and_last_admin_guard(
    client: AsyncClient, database_connection: AsyncConnection, monkeypatch: pytest.MonkeyPatch
):
    monkeypatch.setattr(
        settings, "staff_mfa_encryption_key", SecretStr(Fernet.generate_key().decode())
    )
    root = await seed_staff(database_connection, "root.lifecycle", RoleCode.SUPER_ADMIN)
    login = await client.post(
        STAFF_AUTH + "/login",
        json={
            "login_name": "root.lifecycle",
            "password": PASSWORD,
            "totp_code": parse_uri(root.authenticator_uri).now(),
        },
    )
    assert login.status_code == 200
    admin = bearer(login.json()["access_token"])
    async with AsyncSession(
        bind=database_connection, join_transaction_mode="create_savepoint"
    ) as db:
        async with db.begin():
            entity = LegalEntity(code="TEST-LIFECYCLE", legal_name="Enrollment fixture")
            db.add(entity)
            await db.flush()
            store = Store(legal_entity_id=entity.id, code="LIFE", name="Lifecycle store")
            db.add(store)
            await db.flush()
            store_id = str(store.id)

    async def change(path, body, key=None):
        return await client.post(
            DIRECTORY + path,
            json=body,
            headers=admin | {"Idempotency-Key": str(key or uuid4())},
        )

    denied = await change(
        f"/{root.user_id}/status",
        {"expected_status": "ACTIVE", "status": "DISABLED", "reason": REASON},
    )
    assert denied.status_code == 409
    assert denied.json()["detail"]["code"] == "LAST_EFFECTIVE_SUPER_ADMIN"
    root_reset = await change(f"/{root.user_id}/credential-reset", {"reason": REASON})
    assert root_reset.status_code == 409
    root_grant = (await client.get(DIRECTORY, params={"q": "root.lifecycle"}, headers=admin)).json()
    grant_id = root_grant["items"][0]["roles"][0]["id"]
    response = await change(f"/{root.user_id}/roles/{grant_id}/revoke", {"reason": REASON})
    assert response.status_code == 409

    body = {
        "login_name": "receiving.lifecycle",
        "display_name": "Lifecycle Receiver",
        "employee_code": "LIFE-2",
        "role": "RECEIVER",
        "store_id": store_id,
        "reason": REASON,
    }
    key = uuid4()
    provision = await change("", body, key)
    assert provision.status_code == 201, provision.text
    assert provision.headers["Cache-Control"] == "private, no-store"
    offer = provision.json()
    assert (await change("", body, key)).json() == offer
    assert (await change("", body | {"reason": "Changed reason"}, key)).status_code == 409
    staff = {"login_name": body["login_name"], "password": PASSWORD}
    assert (await client.post(STAFF_AUTH + "/login", json=staff)).status_code == 401
    enrollment = staff | {"enrollment_code": offer["enrollment_code"]}
    assert (await client.post(STAFF_AUTH + "/enrollment", json=enrollment)).status_code == 200
    assert (await client.post(STAFF_AUTH + "/enrollment", json=enrollment)).status_code == 401
    assert (await change("", body, key)).json()["enrollment_code"] is None

    tokens = (await client.post(STAFF_AUTH + "/login", json=staff)).json()
    session = bearer(tokens["access_token"])
    assert (await client.get(DIRECTORY, headers=session)).status_code == 403
    identifier = offer["user_id"]
    reset = await change(f"/{identifier}/credential-reset", {"reason": REASON})
    assert reset.status_code == 200, reset.text
    assert reset.json()["sessions_revoked"] == 1
    assert (await client.get(STAFF_AUTH + "/me", headers=session)).status_code == 401
    assert (
        await client.post(STAFF_AUTH + "/refresh", json={"refresh_token": tokens["refresh_token"]})
    ).status_code == 401
    assert (await client.post(STAFF_AUTH + "/login", json=staff)).status_code == 401

    replacement = staff | {
        "password": PASSWORD + "-reset",
        "enrollment_code": reset.json()["enrollment_code"],
    }
    assert (await client.post(STAFF_AUTH + "/enrollment", json=replacement)).status_code == 200
    updated_login = staff | {"password": replacement["password"]}
    active_tokens = [
        (await client.post(STAFF_AUTH + "/login", json=updated_login)).json() for _ in range(2)
    ]
    for issued in active_tokens:
        assert (
            await client.get(STAFF_AUTH + "/me", headers=bearer(issued["access_token"]))
        ).status_code == 200
    revoked = await change(f"/{identifier}/revoke-sessions", {"reason": REASON})
    assert revoked.status_code == 200
    assert revoked.json()["status"] == "ACTIVE"
    assert revoked.json()["sessions_revoked"] == 2
    for issued in active_tokens:
        assert (
            await client.get(STAFF_AUTH + "/me", headers=bearer(issued["access_token"]))
        ).status_code == 401
        assert (
            await client.post(
                STAFF_AUTH + "/refresh", json={"refresh_token": issued["refresh_token"]}
            )
        ).status_code == 401
    before_disable = (await client.post(STAFF_AUTH + "/login", json=updated_login)).json()
    status = await change(
        f"/{identifier}/status",
        {"expected_status": "ACTIVE", "status": "DISABLED", "reason": REASON},
    )
    assert status.status_code == 200
    assert (
        await client.get(STAFF_AUTH + "/me", headers=bearer(before_disable["access_token"]))
    ).status_code == 401
    assert (
        await client.post(STAFF_AUTH + "/login", json=staff | {"password": replacement["password"]})
    ).status_code == 401
    active = await change(
        f"/{identifier}/status",
        {"expected_status": "DISABLED", "status": "ACTIVE", "reason": REASON},
    )
    assert active.json()["status"] == "ACTIVE"
    audit = await client.get(DIRECTORY + f"/{identifier}/history", headers=admin)
    assert audit.status_code == 200
    assert any(event["action"] == "staff.admin.credential_reset" for event in audit.json())
    assert any(event["action"] == "staff.admin.sessions_revoked" for event in audit.json())
    for secret in (PASSWORD, offer["enrollment_code"], reset.json()["enrollment_code"]):
        assert secret not in audit.text
