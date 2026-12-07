"""Opt-in local Staff client workflow fixture with real roles and deterministic adapters."""

import asyncio
import os
from base64 import b64encode
from contextlib import closing
from io import BytesIO
from uuid import UUID, uuid4

import pytest
import uvicorn
from cryptography.fernet import Fernet
from fastapi import FastAPI, HTTPException
from PIL import Image
from pydantic import BaseModel, SecretStr
from pyotp import parse_uri
from sqlalchemy import func, select
from test_business_operations import approve_invoice_policy
from test_commerce_foundation import ScopedSessions, Shop, capture_notice, good, payment_webhook
from test_commerce_foundation import payment_secret as payment_secret
from test_commerce_foundation import scenario as scenario
from test_commerce_foundation import shop as shop
from test_customer_otp import TestSender
from test_staff_auth import PASSWORD

from app.core.config import settings
from app.main import app
from app.modules.customer_support.models import SupportCase
from app.modules.delivery import proof
from app.modules.delivery.models import DispatchLine
from app.modules.delivery.proof_models import DeliveryProof, DoorPayment
from app.modules.delivery.returns_models import ReturnReceipt
from app.modules.identity.authorization import RoleCode
from app.modules.identity.customer_otp import get_otp_sender
from app.modules.identity.provision_staff import provision_staff
from app.modules.identity.router import get_staff_actor
from app.modules.ingestion import evidence
from app.modules.ingestion.evidence_models import EvidenceObject
from app.modules.inventory.models import Bin, Lot
from app.modules.invoicing.models import Invoice
from app.modules.notifications.models import OutboxEvent
from app.modules.orders.models import Order
from app.modules.payments.models import PaymentAttempt
from app.modules.payments.providers import LocalHostedProvider
from app.modules.payments.refunds import process_refunds
from app.modules.taxation.models import DeliveryTaxProfile


class SubmittedSystemDraft(BaseModel):
    draft: UUID
    version: UUID
    label: UUID
    photo: UUID
    source: UUID
    lot_evidence: UUID


class SystemSetup(BaseModel):
    store: UUID
    postal_code: str
    enrollment_code: str


async def test_serve_operational_fixture(
    shop: Shop, payment_secret: str, monkeypatch: pytest.MonkeyPatch
):
    assert os.getenv("WHITE_CLOUD_STAFF_E2E") == "true"
    assert settings.app_env == "test"
    system = os.getenv("WHITE_CLOUD_SYSTEM_E2E") == "true"
    store = shop.scenario.store
    monkeypatch.setattr(settings, "assisted_checkout_enabled", True)
    monkeypatch.setattr(settings, "assisted_pay_at_door_store_ids", [store])
    monkeypatch.setattr(
        settings, "staff_mfa_encryption_key", SecretStr(Fernet.generate_key().decode())
    )
    monkeypatch.setattr(
        settings, "delivery_otp_secret", SecretStr("isolated-staff-wire-otp-secret-only")
    )
    if system:
        assert settings.s3_bucket == "white-cloud-system-test"
        with closing(evidence._storage_client()) as storage:
            storage.head_bucket(Bucket=settings.s3_bucket)
    else:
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
    customer_codes = TestSender()
    browser_manager = None
    browser_super = None
    system_order = None
    observed = False
    staff_evidence = None
    system_draft = None
    system_lot = None
    approved = False
    published = False
    system_setup = None
    system_case = None
    if system:
        monkeypatch.setattr(settings, "customer_otp_secret", SecretStr(uuid4().hex + uuid4().hex))
        monkeypatch.setattr(settings, "payment_manager_refund_limit_paise", 400)
        monkeypatch.setitem(app.dependency_overrides, get_otp_sender, lambda: customer_codes)
        await approve_invoice_policy(shop)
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
        if system:
            browser_manager = await provision_staff(
                db,
                store_id=store,
                login_name="manager.system-web",
                employee_code="SYSTEM-WEB",
                display_name="System Admin Manager",
                role=RoleCode.MANAGER,
                password=PASSWORD,
            )
            browser_super = await provision_staff(
                db,
                login_name="super.system-web",
                employee_code="SYSTEM-SUPER",
                display_name="System Super Admin",
                role=RoleCode.SUPER_ADMIN,
                password=PASSWORD,
            )
            setup_tax_profile = await db.scalar(select(DeliveryTaxProfile.id).limit(1))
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
        if not system:
            done.set()
        return {"ok": True}

    @fixture.post("/__staff_test__/reconcile")
    async def reconcile():
        await shop.sweep()
        return {"ok": True}

    if system:

        @fixture.get("/__system__/state")
        async def system_state():
            async with shop.sessions() as db:
                invoice = await db.scalar(
                    select(Invoice.id).where(Invoice.order_id == system_order)
                )
                lot = await db.get(Lot, shop.scenario.lot)
                return {
                    "order": system_order,
                    "observed": observed,
                    "invoiced": invoice is not None,
                    "store": store,
                    "physical": lot.physical_on_hand,
                    "sellable": lot.sellable_on_hand,
                    "evidence": staff_evidence,
                    "draft": system_draft,
                    "lot": system_lot,
                    "product_approved": approved,
                    "product_published": published,
                    "support_case": system_case,
                }

        @fixture.post("/__system__/draft")
        async def submitted_draft(body: SubmittedSystemDraft):
            nonlocal system_draft
            system_draft = body
            return {"ok": True}

        @fixture.post("/__system__/lot/{lot_id}")
        async def received_lot(lot_id: UUID):
            nonlocal system_lot
            async with shop.sessions() as db:
                lot = await db.get(Lot, lot_id)
                assert lot and lot.store_id == store and lot.blocked_on_hand == 2
                assert lot.product_version_id == system_draft.version
            system_lot = lot_id
            return {"ok": True}

        @fixture.post("/__system__/product/{stage}")
        async def product_stage(stage: str):
            nonlocal approved, published
            if stage == "approved" and system_draft:
                approved = True
            elif stage == "published" and system_lot:
                published = True
            else:
                raise HTTPException(409)
            return {"ok": True}

        @fixture.post("/__system__/evidence/{evidence_id}")
        async def verified_evidence(evidence_id: UUID):
            nonlocal staff_evidence
            async with shop.sessions() as db:
                record = await db.get(EvidenceObject, evidence_id)
                assert record and record.store_id == store
                assert await evidence.download(record) == image.getvalue()
            staff_evidence = evidence_id
            return {"verified": True}

        @fixture.get("/__system__/admin")
        async def admin_login():
            return {
                "code": parse_uri(browser_manager.authenticator_uri).now(),
                "super_code": parse_uri(browser_super.authenticator_uri).now(),
                "tax_profile": setup_tax_profile,
            }

        @fixture.post("/__system__/setup")
        async def setup_ready(payload: SystemSetup):
            nonlocal system_setup
            system_setup = payload
            return {"ok": True}

        @fixture.get("/__system__/setup")
        async def setup_state():
            return system_setup

        @fixture.post("/__system__/observed/{order_id}")
        async def order_seen(order_id: UUID):
            nonlocal observed
            if system_order != order_id:
                raise HTTPException(409)
            observed = True
            return {"ok": True}

        @fixture.post("/__system__/case/{case_id}")
        async def customer_case_ready(case_id: UUID):
            nonlocal system_case
            async with shop.sessions() as db:
                case = await db.get(SupportCase, case_id)
                if case is None or case.order_id != system_order:
                    raise HTTPException(409)
            system_case = case_id
            return {"ok": True}

        @fixture.post("/__system__/process-refund")
        async def settle_local_refund():
            if system_case is None:
                raise HTTPException(409)
            applied = await process_refunds(
                ScopedSessions(shop.sessions), LocalHostedProvider(payment_secret)
            )
            return {"applied": applied}

        @fixture.get("/__customer_test__/otp/{challenge}")
        async def customer_otp(challenge: UUID):
            code = customer_codes.codes.get(str(challenge))
            if not code:
                raise HTTPException(404)
            return {"code": code}

        @fixture.post("/__customer_test__/capture/{order_id}")
        async def capture(order_id: UUID):
            nonlocal system_order
            async with shop.sessions() as db:
                order = await db.get(Order, order_id)
                attempt = await db.scalar(
                    select(PaymentAttempt).where(PaymentAttempt.order_id == order_id)
                )
                assert order and attempt
                notice = capture_notice({"id": str(attempt.id)}, order.payable_paise)
            good(await payment_webhook(shop, notice, payment_secret), 202)
            async with shop.sessions() as db:
                event = await db.scalar(
                    select(OutboxEvent.id).where(
                        OutboxEvent.aggregate_id == order_id,
                        OutboxEvent.event_type == "ORDER_CONFIRMED",
                    )
                )
                assert event is not None
            system_order = order_id
            return {"confirmed": True, "notification_enqueued": True}

        @fixture.post("/__customer_test__/completed")
        async def finish_system():
            done.set()
            return {"ok": True}

    fixture.mount("/", app)
    server = uvicorn.Server(
        uvicorn.Config(fixture, host="0.0.0.0", port=8000, access_log=False, lifespan="off")
    )
    task = asyncio.create_task(server.serve())
    try:
        await asyncio.wait_for(done.wait(), timeout=360 if system else 240)
    finally:
        server.should_exit = True
        await task
