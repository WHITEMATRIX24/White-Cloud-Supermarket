"""Opt-in local Staff client workflow fixture with real roles and deterministic adapters."""

import asyncio
import os
from base64 import b64encode
from io import BytesIO
from uuid import UUID

import pytest
import uvicorn
from cryptography.fernet import Fernet
from fastapi import FastAPI
from PIL import Image
from pydantic import SecretStr
from pyotp import parse_uri
from sqlalchemy import func, select
from test_commerce_foundation import Shop
from test_commerce_foundation import scenario as scenario
from test_commerce_foundation import shop as shop
from test_staff_auth import PASSWORD

from app.core.config import settings
from app.main import app
from app.modules.delivery import proof
from app.modules.delivery.models import DispatchLine
from app.modules.delivery.proof_models import DeliveryProof, DoorPayment
from app.modules.delivery.returns_models import ReturnReceipt
from app.modules.identity.authorization import RoleCode
from app.modules.identity.provision_staff import provision_staff
from app.modules.identity.router import get_staff_actor
from app.modules.ingestion import evidence
from app.modules.inventory.models import Bin, Lot
from app.modules.orders.models import Order


async def test_serve_operational_fixture(shop: Shop, monkeypatch: pytest.MonkeyPatch):
    assert os.getenv("WHITE_CLOUD_STAFF_E2E") == "true"
    assert settings.app_env == "test"
    store = shop.scenario.store
    monkeypatch.setattr(settings, "assisted_checkout_enabled", True)
    monkeypatch.setattr(settings, "assisted_pay_at_door_store_ids", [store])
    monkeypatch.setattr(
        settings, "staff_mfa_encryption_key", SecretStr(Fernet.generate_key().decode())
    )
    monkeypatch.setattr(
        settings, "delivery_otp_secret", SecretStr("isolated-staff-wire-otp-secret-only")
    )
    objects = {}
    monkeypatch.setattr(
        evidence, "_private_put", lambda key, mime, data: objects.update({key: data})
    )
    monkeypatch.setattr(evidence, "_get_object", objects.__getitem__)

    codes = {}
    image = BytesIO()
    Image.new("RGB", (2, 2), "white").save(image, format="PNG")

    class Sender:
        async def send_code(self, *, phone_e164, code, message_id):
            assert phone_e164 == "+919810000001"
            codes[str(message_id)] = code

    await shop.address()
    enrollments = {}
    async with shop.sessions() as db:
        transfer_bin = Bin(store_id=store, code="COUNT-TRANSIT")
        db.add(transfer_bin)
        await db.flush()
        transfer_bin_id = transfer_bin.id
        for role in (
            RoleCode.RECEIVER,
            RoleCode.PICKER_PACKER,
            RoleCode.RIDER,
            RoleCode.MANAGER,
            RoleCode.CALL_DESK_AGENT,
        ):
            enrollments[role.value] = await provision_staff(
                db,
                store_id=store,
                login_name=f"{role.value.lower()}.workflow",
                employee_code=f"WIRE-{role.value}",
                display_name=role.value,
                role=role,
                password=PASSWORD,
            )
    monkeypatch.delitem(app.dependency_overrides, get_staff_actor)
    monkeypatch.setitem(app.dependency_overrides, proof.get_delivery_otp_sender, Sender)
    fixture = FastAPI(docs_url=None, redoc_url=None, openapi_url=None)
    done = asyncio.Event()

    @fixture.get("/__staff_test__/context")
    async def context():
        manager = enrollments["MANAGER"]
        return {
            "manager_code": parse_uri(manager.authenticator_uri).now(),
            "rider_id": enrollments["RIDER"].user_id,
            "store": store,
            "other": shop.scenario.other_store,
            "category": shop.scenario.category,
            "evidence": shop.scenario.evidence,
            "lot": shop.scenario.lot,
            "bin": shop.scenario.bin_id,
            "transfer_bin": transfer_bin_id,
            "png": b64encode(image.getvalue()).decode(),
        }

    @fixture.get("/__staff_test__/otp/{challenge}")
    async def otp(challenge: UUID):
        return {"code": codes[str(challenge)]}

    @fixture.get("/__staff_test__/records")
    async def records():
        async with shop.sessions() as db:
            lot = await db.get(Lot, shop.scenario.lot)
            rows = await db.execute(select(Order.public_ref, Order.status))
            return {
                "orders": dict(rows.all()),
                "physical": lot.physical_on_hand,
                "sellable": lot.sellable_on_hand,
                "blocked": lot.blocked_on_hand,
                "dispatches": await db.scalar(select(func.count()).select_from(DispatchLine)),
                "proofs": await db.scalar(select(func.count()).select_from(DeliveryProof)),
                "payments": await db.scalar(select(func.count()).select_from(DoorPayment)),
                "returns": await db.scalar(select(func.count()).select_from(ReturnReceipt)),
            }

    @fixture.post("/__staff_test__/completed")
    async def completed():
        done.set()
        return {"ok": True}

    @fixture.post("/__staff_test__/reconcile")
    async def reconcile():
        await shop.sweep()
        return {"ok": True}

    fixture.mount("/", app)
    server = uvicorn.Server(
        uvicorn.Config(fixture, host="0.0.0.0", port=8000, access_log=False, lifespan="off")
    )
    task = asyncio.create_task(server.serve())
    try:
        await asyncio.wait_for(done.wait(), timeout=240)
    finally:
        server.should_exit = True
        await task
