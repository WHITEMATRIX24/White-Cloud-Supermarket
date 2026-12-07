"""Opt-in Admin Web fixture served over loopback with isolated SQL and Redis."""

import asyncio
import os
from datetime import UTC, date, datetime, timedelta
from io import BytesIO
from uuid import uuid4

import pytest
import uvicorn
from cryptography.fernet import Fernet
from fastapi import FastAPI
from PIL import Image
from pydantic import SecretStr
from pyotp import parse_uri
from sqlalchemy import select, update
from test_business_operations import approve_invoice_policy, prove_delivery
from test_commerce_foundation import (
    ScopedSessions,
    Shop,
    _another_lot,
    capture_notice,
    good,
    hosted_payment,
    payment_webhook,
)
from test_commerce_foundation import call_desk as call_desk
from test_commerce_foundation import payment_secret as payment_secret
from test_commerce_foundation import scenario as scenario
from test_commerce_foundation import shop as shop
from test_fulfilment import delivery_codes as delivery_codes
from test_fulfilment import delivery_post, dispatch_bag, door_order, packed_with_rider
from test_fulfilment import picker as picker
from test_fulfilment import rider as rider
from test_ingestion import Data, _attach, _confirm, _review
from test_inventory_integrity import adjustment_body, count_body, post
from test_staff_auth import PASSWORD

from app.core.config import settings
from app.main import app
from app.modules.catalogue import router as catalogue_router
from app.modules.catalogue.intake import intake_snapshot
from app.modules.catalogue.models import ProductVersion
from app.modules.identity.assignments import grant_role
from app.modules.identity.authorization import RoleCode
from app.modules.identity.provision_staff import provision_staff
from app.modules.identity.router import get_staff_actor
from app.modules.identity.staff_models import AuthSession
from app.modules.notifications.models import NotificationTemplate, OutboxEvent
from app.modules.notifications.providers import FailingSmsProvider, LocalSmsProvider
from app.modules.notifications.worker import send_notifications
from app.modules.orders.models import Order
from app.modules.payments.providers import LocalHostedProvider
from app.modules.payments.refunds import process_refunds
from app.modules.platform.models import Store
from app.modules.taxation.models import DeliveryTaxProfile


async def test_admin_web_loopback(
    shop: Shop,
    payment_secret: str,
    picker,
    rider,
    call_desk,
    delivery_codes,
    monkeypatch: pytest.MonkeyPatch,
):
    assert os.getenv("WHITE_CLOUD_ADMIN_E2E") == "true" and settings.app_env == "test"
    monkeypatch.setattr(
        settings, "staff_mfa_encryption_key", SecretStr(Fernet.generate_key().decode())
    )
    store = shop.scenario.store
    scoped = shop.scenario
    failed_path, failed_plan, failed_bag = await packed_with_rider(
        shop, payment_secret, picker, rider
    )
    await dispatch_bag(shop, failed_path, failed_plan, failed_bag)
    good(await delivery_post(shop, failed_path + "/failure", {"reason": "DELIVERY_REFUSED"}))
    invoice_path, invoice_plan, invoice_bag = await packed_with_rider(
        shop, payment_secret, picker, rider
    )
    delivered_order = await dispatch_bag(shop, invoice_path, invoice_plan, invoice_bag)
    await prove_delivery(shop, invoice_path, delivery_codes)
    await approve_invoice_policy(shop)
    invoice_order_id = delivered_order["id"]
    support = good(
        await shop.request(
            "POST",
            f"/orders/{invoice_order_id}/support-cases",
            {"category": "PAYMENT", "message": "Request a reviewed adjustment after delivery"},
        ),
        201,
    )
    monkeypatch.setattr(settings, "payment_manager_refund_limit_paise", 400)
    order, attempt, amount = await hosted_payment(shop)
    good(await payment_webhook(shop, capture_notice(attempt, amount), payment_secret), 202)
    mismatch = capture_notice(attempt, amount, payment_id="admin_mismatched_link_payment")
    mismatch["capture"]["link_id"] = "wrong_verified_link"
    good(await payment_webhook(shop, mismatch, payment_secret), 202)
    scoped.actor = call_desk[0].id
    cash_order, cash_due = await door_order(shop, monkeypatch)
    cash_path, cash_plan, cash_bag = await packed_with_rider(
        shop, payment_secret, picker, rider, cash_order
    )
    await dispatch_bag(shop, cash_path, cash_plan, cash_bag)
    good(await delivery_post(shop, cash_path + "/cash-collection", {"amount_paise": cash_due}), 201)
    await prove_delivery(shop, cash_path, delivery_codes)
    fixture = FastAPI(docs_url=None, redoc_url=None, openapi_url=None)
    complete = asyncio.Event()
    sample = BytesIO()
    Image.new("RGB", (12, 12), (38, 45, 98)).save(sample, "JPEG")

    async def fixture_image(_):
        return sample.getvalue()

    monkeypatch.setattr(catalogue_router, "download", fixture_image)
    monkeypatch.setattr(settings, "notification_max_attempts", 1)
    async with shop.sessions() as db:
        tax_id = await db.scalar(select(DeliveryTaxProfile.id).limit(1))
        manager = await provision_staff(
            db,
            login_name="manager.admin-test",
            employee_code="ADMIN-1",
            display_name="Fixture Manager",
            role=RoleCode.MANAGER,
            store_id=store,
            password=PASSWORD,
        )
        admin = await provision_staff(
            db,
            login_name="super.admin-test",
            employee_code="ADMIN-2",
            display_name="Fixture Super Admin",
            role=RoleCode.SUPER_ADMIN,
            password=PASSWORD,
        )
        receiver = await provision_staff(
            db,
            login_name="receiver.admin-test",
            employee_code="ADMIN-3",
            display_name="Fixture Receiver",
            role=RoleCode.RECEIVER,
            store_id=store,
            password=PASSWORD,
        )
        related = await db.get(Store, shop.scenario.other_store)
        second = Store(
            legal_entity_id=related.legal_entity_id, code="SECOND", name="Second assigned store"
        )
        db.add(second)
        await db.flush()
        second_id = second.id
        await grant_role(
            db,
            user_id=manager.user_id,
            role=RoleCode.MANAGER,
            store_id=second.id,
            request_id=uuid4(),
        )
        product = await db.get(ProductVersion, scoped.version)
        tax = product.tax_classification_id
        original_content = (await intake_snapshot(db, product)).model_dump(mode="json")
        source_order = await db.get(Order, order["id"])
        notification = OutboxEvent(
            id=uuid4(),
            aggregate_type="order",
            aggregate_id=source_order.id,
            version=1,
            event_type="ADMIN_TEST_REPLAY",
            store_id=store,
            customer_id=source_order.customer_id,
            payload={"public_ref": source_order.public_ref},
            next_at=datetime.now(UTC) - timedelta(days=1),
        )
        db.add_all(
            [
                notification,
                NotificationTemplate(
                    event_type=notification.event_type,
                    channel="SMS",
                    revision=1,
                    approved_by=admin.user_id,
                    template_ref="admin_fixture_approved",
                ),
            ]
        )
        replay_event = notification.id
    assert (
        await send_notifications(ScopedSessions(shop.sessions), FailingSmsProvider(), limit=1) == 0
    )
    async with shop.sessions() as db:
        assert (await db.get(OutboxEvent, replay_event)).state == "DEAD"
    scoped.actor = scoped.checker
    count_lot = await _another_lot(shop, qty=3)
    scoped.actor = receiver.user_id
    count = good(
        await post(
            scoped,
            "counts",
            {
                "locations": [{"lot_id": str(count_lot), "bin_id": str(scoped.bin_id)}],
            },
        )
    )
    observed = count["lines"][0]["expected"] - 1
    good(await post(scoped, f"counts/{count['id']}/submit", count_body(scoped, count, observed)))
    scoped.actor = scoped.receiver
    intake = Data(
        client=scoped.client,
        store=store,
        other=scoped.other_store,
        receiver=scoped.receiver,
        manager=manager.user_id,
        picker=picker,
        evidence=scoped.evidence["LABEL"],
        other_evidence=scoped.evidence["PRODUCT"],
        supplier=scoped.supplier,
        actor=scoped.receiver,
    )
    draft = good(await intake.request("POST", "/v1/staff/ingestion/drafts", intake.draft_body()))
    base = f"/v1/staff/ingestion/drafts/{draft['id']}"
    revision = await _attach(intake, base, draft["revision"])
    fields = {
        "name": "Admin review fixture",
        "brand": "Fixture",
        "category_id": str(scoped.category),
        "tax_classification_id": str(tax),
        "net_quantity": "250",
        "quantity_unit": "ml",
        "mrp_paise": 5000,
        "is_packaged_food": False,
        "manufacturer": {"state": "CAPTURED", "value": "Fixture maker"},
    }
    edited = good(
        await intake.request(
            "PATCH",
            base,
            {
                "expected_revision": revision,
                "fields": [{"field": key, "value": value} for key, value in fields.items()],
            },
        )
    )
    revision = edited["revision"]
    for candidate in (await intake.comparison(draft["id"]))["observations"]:
        revision = await _confirm(intake, base, revision, candidate)
    revision = await _review(intake, base, revision)
    submitted = good(
        await intake.request("POST", base + "/submit", {"expected_revision": revision})
    )
    review_version = submitted["draft"]["submitted_version_id"]
    receipt = good(
        await delivery_post(
            shop,
            "/v1/staff/receipts",
            {
                "store_id": str(store),
                "supplier_id": str(scoped.supplier),
                "client_event_id": str(uuid4()),
                "lines": [
                    {
                        "product_version_id": review_version,
                        "bin_id": str(scoped.bin_id),
                        "batch_no": "ADMIN-CATALOGUE",
                        "expires_on": (date.today() + timedelta(days=30)).isoformat(),
                        "pack_mrp_paise": 5000,
                        "quantity": 2,
                    }
                ],
            },
        ),
        201,
    )
    # The fixture seeds known records using the existing backend test helpers.
    # Live HTTP requests resolve actual Staff session credentials.
    monkeypatch.delitem(app.dependency_overrides, get_staff_actor)

    @fixture.get("/__admin_fixture__/context")
    async def context():
        return {
            "manager_code": parse_uri(manager.authenticator_uri).now(),
            "super_code": parse_uri(admin.authenticator_uri).now(),
            "store": store,
            "second_store": second_id,
            "other_store": shop.scenario.other_store,
            "version": shop.scenario.version,
            "order_id": order["id"],
            "payment_attempt": attempt["id"],
            "notification_event": replay_event,
            "tax_profile_id": tax_id,
            "count_id": count["id"],
            "adjustment": adjustment_body(scoped, count, delta=-1),
            "lot": count_lot,
            "draft_id": draft["id"],
            "review_version": review_version,
            "review_lot": receipt["lot_ids"][0],
            "original_content": original_content,
            "evidence": scoped.evidence,
            "invoice_order": invoice_order_id,
            "support_case": support,
            "failed_task": failed_path.rsplit("/", 1)[1],
            "cash_order": cash_order["id"],
            "cash_due": cash_due,
            "rider": rider,
        }

    @fixture.post("/__admin_fixture__/expire-manager-access")
    async def expire():
        async with shop.sessions() as db:
            await db.execute(
                update(AuthSession)
                .where(AuthSession.user_id == manager.user_id)
                .values(
                    access_expires_at=datetime.now(UTC) - timedelta(seconds=1),
                )
            )
        return {"ok": True}

    @fixture.post("/__admin_fixture__/complete")
    async def done():
        complete.set()
        return {"ok": True}

    @fixture.post("/__admin_fixture__/process-refunds")
    async def refunds():
        return {
            "applied": await process_refunds(
                ScopedSessions(shop.sessions), LocalHostedProvider(payment_secret)
            )
        }

    @fixture.post("/__admin_fixture__/process-notifications")
    async def notifications():
        sender = LocalSmsProvider()
        run = await asyncio.gather(
            send_notifications(ScopedSessions(shop.sessions), sender),
            send_notifications(ScopedSessions(shop.sessions), sender),
        )
        return {"submitted": sum(run)}

    fixture.mount("/", app)
    server = uvicorn.Server(
        uvicorn.Config(fixture, host="0.0.0.0", port=8000, access_log=False, lifespan="off")
    )
    task = asyncio.create_task(server.serve())
    try:
        await asyncio.wait_for(complete.wait(), timeout=240)
    finally:
        server.should_exit = True
        await task
