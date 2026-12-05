from asyncio import gather
from io import BytesIO
from json import loads
from uuid import UUID, uuid4

import httpx
import pytest
from PIL import Image
from pydantic import SecretStr
from sqlalchemy import select, text
from sqlalchemy.exc import DBAPIError
from test_commerce_foundation import ScopedSessions, Shop, good
from test_commerce_foundation import call_desk as commerce_call_desk
from test_commerce_foundation import payment_secret as commerce_payment_secret
from test_commerce_foundation import scenario as commerce_scenario
from test_commerce_foundation import shop as commerce_shop
from test_fulfilment import delivery_codes as proof_codes
from test_fulfilment import delivery_post, dispatch_bag, door_order, packed_with_rider
from test_fulfilment import picker as assigned_picker
from test_fulfilment import rider as assigned_rider
from test_publication import assert_problem

from app.core.config import settings
from app.modules.catalogue import media
from app.modules.notifications import providers as channels
from app.modules.notifications.models import NotificationAttempt, NotificationRecord, OutboxEvent
from app.modules.notifications.providers import FailingSmsProvider, LocalSmsProvider
from app.modules.notifications.worker import send_notifications
from app.modules.payments.providers import LocalHostedProvider
from app.modules.payments.refunds import process_refunds
from app.modules.taxation.commerce import compute_tax

shop = commerce_shop
scenario = commerce_scenario
payment_secret = commerce_payment_secret
picker = assigned_picker
rider = assigned_rider
delivery_codes = proof_codes
call_desk = commerce_call_desk


async def test_outbox_retries_and_replays_without_rewriting_order(shop: Shop, monkeypatch):
    order = good(await shop.place(await shop.quote()), 201)
    good(
        await shop.request(
            "POST", f"/orders/{order['id']}/cancel", {"expected_revision": order["revision"]}
        )
    )
    owner = shop.scenario.admin
    shop.scenario.actor = owner
    template = {
        "event_type": "ORDER_CANCELLED",
        "channel": "SMS",
        "template_ref": "approved_cancellation_fixture",
        "expected_revision": 0,
    }
    good(await delivery_post(shop, "/v1/admin/notification-templates", template), 201)
    async with shop.sessions() as db:
        event = await db.scalar(select(OutboxEvent))
        event_id = event.id
        assert event.payload.keys() == {"public_ref"}
    monkeypatch.setattr(settings, "notification_max_attempts", 1)
    sessions = ScopedSessions(shop.sessions)
    assert await send_notifications(sessions, FailingSmsProvider()) == 0
    async with shop.sessions() as db:
        assert (await db.get(OutboxEvent, event_id)).state == "DEAD"
    path = f"/v1/admin/stores/{shop.scenario.store}/notification-outbox/{event_id}/replay"
    good(
        await delivery_post(
            shop, path, {"verified_unsent": True, "reason": "Provider attempt failed"}
        )
    )
    result = await gather(
        send_notifications(sessions, LocalSmsProvider()),
        send_notifications(sessions, LocalSmsProvider()),
    )
    assert sorted(result) == [0, 1]
    async with shop.sessions() as db:
        row = await db.get(OutboxEvent, event_id)
        attempts = list(
            await db.scalars(select(NotificationAttempt).order_by(NotificationAttempt.number))
        )
        record = await db.scalar(select(NotificationRecord))
        assert (row.state, record.state) == ("DONE", "SUBMITTED")
        assert [attempt.outcome for attempt in attempts] == ["RETRYABLE_FAILURE", "SUBMITTED"]
    assert good(await shop.request("GET", f"/orders/{order['id']}"))["status"] == "CANCELLED"


async def test_support_ownership_internal_messages_and_authorized_refund(
    shop: Shop, payment_secret: str, monkeypatch
):
    from test_fulfilment import order_to_pick

    order = await order_to_pick(shop, payment_secret)
    body = {"category": "PAYMENT", "message": "A charge appears twice in my bank app"}
    assert_problem(
        await shop.request("POST", f"/orders/{order['id']}/support-cases", body, customer=1),
        404,
        "ORDER_NOT_FOUND",
    )
    case = good(await shop.request("POST", f"/orders/{order['id']}/support-cases", body), 201)
    own = f"/customer/support-cases/{case['id']}"
    assert_problem(await shop.request("GET", own, customer=1), 404, "SUPPORT_CASE_NOT_FOUND")
    store = f"/v1/manager/stores/{shop.scenario.store}/support-cases/{case['id']}"
    wrong_store = store.replace(str(shop.scenario.store), str(shop.scenario.other_store))
    assert_problem(await shop.scenario.client.get(wrong_store), 403, "STORE_SCOPE_DENIED")
    good(
        await delivery_post(
            shop,
            store + "/messages",
            {"message": "Verified bank reference internally", "internal": True},
        ),
        201,
    )
    assert len(good(await shop.request("GET", own))["messages"]) == 1
    reviewed = good(
        await delivery_post(
            shop,
            store + "/state",
            {
                "expected_revision": case["revision"] + 1,
                "state": "UNDER_REVIEW",
                "reason": "Checked exact charge",
            },
        )
    )
    monkeypatch.setattr(settings, "payment_manager_refund_limit_paise", 200)
    remedy = {
        "expected_revision": reviewed["revision"],
        "amount_paise": 300,
        "reason": "Approved adjustment",
    }
    assert_problem(
        await delivery_post(shop, store + "/refund", remedy), 403, "REFUND_REQUIRES_SUPER_ADMIN"
    )
    escalated = good(
        await delivery_post(
            shop,
            store + "/state",
            {
                "expected_revision": reviewed["revision"],
                "state": "ESCALATED",
                "reason": "Over manager cap",
            },
        )
    )
    shop.scenario.actor = shop.scenario.admin
    remedy["expected_revision"] = escalated["revision"]
    key = uuid4()
    decision = good(await delivery_post(shop, store + "/refund", remedy, key), 201)
    assert good(await delivery_post(shop, store + "/refund", remedy, key), 201) == decision
    assert_problem(
        await delivery_post(shop, store + "/refund", remedy), 409, "SUPPORT_CASE_REVISION_CONFLICT"
    )
    assert decision["mode"] == "GATEWAY"
    resolution = {
        "state": "RESOLVED",
        "reason": "Refund settled",
        "expected_revision": escalated["revision"] + 1,
    }
    assert_problem(
        await delivery_post(shop, store + "/state", resolution), 409, "SUPPORT_REMEDY_NOT_SETTLED"
    )
    assert (
        await process_refunds(ScopedSessions(shop.sessions), LocalHostedProvider(payment_secret))
        == 1
    )
    assert good(await delivery_post(shop, store + "/state", resolution))["state"] == "RESOLVED"


async def test_issued_invoice_and_credit_note_are_stable(
    shop: Shop, payment_secret: str, picker: UUID, rider: UUID, delivery_codes
):
    path, body, bag = await packed_with_rider(shop, payment_secret, picker, rider)
    active = await dispatch_bag(shop, path, body, bag)
    order_id = active["id"]
    shop.scenario.actor = shop.scenario.admin
    policy_path = f"/v1/admin/stores/{shop.scenario.store}/invoice-policies"
    good(
        await delivery_post(
            shop,
            policy_path,
            {
                "expected_revision": 0,
                "registration_ref": "TEST-REGISTRATION",
                "gstin": "29ABCDE1234F1Z5",
                "billing_address": "Fixture <Office>, Bengaluru",
                "invoice_series": "INV",
                "credit_series": "CN",
                "fiscal_start_month": 4,
                "review_ref": "CA-TEST-APPROVED",
            },
        ),
        201,
    )
    shop.scenario.actor = shop.scenario.checker
    issue = f"/v1/manager/stores/{shop.scenario.store}/orders/{order_id}/invoice"
    assert_problem(await delivery_post(shop, issue), 409, "INVOICE_REQUIRES_VERIFIED_DELIVERY")
    shop.scenario.actor = rider
    challenge = good(await delivery_post(shop, path + "/otp"), 202)
    good(
        await delivery_post(
            shop,
            path + "/delivery-proof",
            {
                "challenge_id": challenge["challenge_id"],
                "code": delivery_codes[challenge["challenge_id"]],
            },
        )
    )
    shop.scenario.actor = shop.scenario.checker
    first, retry = await gather(delivery_post(shop, issue), delivery_post(shop, issue))
    invoice = good(first, 201)
    assert invoice == good(retry, 201)
    document = good(await shop.request("GET", f"/orders/{order_id}/invoice"))
    assert invoice["total_paise"] == document["total_paise"]
    assert_problem(
        await shop.request("GET", f"/orders/{order_id}/invoice", customer=1), 404, "ORDER_NOT_FOUND"
    )
    printable = await shop.request("GET", f"/orders/{order_id}/invoice/print")
    assert printable.status_code == 200 and "&lt;Office&gt;" in printable.text
    payment = good(await shop.request("GET", f"/orders/{order_id}/payment"))
    refund = good(
        await delivery_post(
            shop,
            f"/v1/manager/stores/{shop.scenario.store}/payment-captures/{payment['captures'][0]['id']}/refunds",
            {"amount_paise": 300, "reason": "SUPPORT_APPROVED"},
        ),
        201,
    )
    assert (
        await process_refunds(ScopedSessions(shop.sessions), LocalHostedProvider(payment_secret))
        == 1
    )
    credits = f"/v1/manager/stores/{shop.scenario.store}/invoices/{invoice['id']}/credit-notes"
    adjustment = {
        "refund_id": refund["id"],
        "reason": "Reviewed customer adjustment",
        "review_ref": "CA-TEST-CREDIT",
        "items": [
            {
                "invoice_line_id": document["lines"][0]["id"],
                "quantity": 0,
                "tax": {"taxable_paise": 300},
            }
        ],
    }
    note = good(await delivery_post(shop, credits, adjustment), 201)
    assert note["amount_paise"] == 300
    assert_problem(
        await delivery_post(shop, credits, adjustment), 409, "CREDIT_NOTE_ALREADY_ISSUED"
    )
    assert good(await shop.request("GET", f"/orders/{order_id}/invoice")) == document
    async with shop.sessions() as db:
        with pytest.raises(DBAPIError):
            async with db.begin_nested():
                await db.execute(
                    text("UPDATE invoices SET total_paise = total_paise + 1 WHERE id = :id"),
                    {"id": UUID(invoice["id"])},
                )


async def test_public_catalogue_media_requires_approval_and_separate_storage(
    shop: Shop, monkeypatch
):
    files = {}

    def put(key, media_type, data):
        assert key.startswith("private/catalogue-media/") and media_type == "image/webp"
        files[key] = data

    monkeypatch.setattr(media, "_private_put", put)
    monkeypatch.setattr(media, "_get_object", lambda key: files[key])
    fixture = BytesIO()
    Image.new("RGB", (30, 30), "blue").save(fixture, format="PNG")
    store, version = shop.scenario.store, shop.scenario.version
    path = f"/v1/manager/stores/{store}/products/{version}/media"

    async def upload(mime):
        return await shop.scenario.client.post(
            path,
            headers={"Idempotency-Key": str(uuid4())},
            data={"alt_text": "Front view"},
            files={"file": ("fixture.png", fixture.getvalue(), mime)},
        )

    shop.scenario.actor = shop.scenario.maker
    assert_problem(await upload("image/jpeg"), 422, "PRODUCT_MEDIA_INVALID_IMAGE")
    uploaded = good(await upload("image/png"), 201)
    public = f"/v1/catalogue/media/{uploaded['id']}?store_id={store}"
    assert_problem(await shop.scenario.client.get(public), 404, "PRODUCT_MEDIA_NOT_FOUND")
    state = f"/v1/manager/stores/{store}/media/{uploaded['id']}/state"
    assert_problem(
        await delivery_post(shop, state, {"action": "publish"}),
        409,
        "PRODUCT_MEDIA_APPROVAL_REQUIRED",
    )
    assert_problem(
        await delivery_post(shop, state, {"action": "approve"}),
        409,
        "PRODUCT_MEDIA_REQUIRES_SEPARATE_APPROVAL",
    )
    shop.scenario.actor = shop.scenario.checker
    good(await delivery_post(shop, state, {"action": "approve"}))
    assert_problem(await shop.scenario.client.get(public), 404, "PRODUCT_MEDIA_NOT_FOUND")
    good(await delivery_post(shop, state, {"action": "publish"}))
    served = await shop.scenario.client.get(public)
    assert served.status_code == 200 and served.headers["content-type"] == "image/webp"
    private = f"/v1/catalogue/media/{shop.scenario.evidence['PRODUCT_IMAGE']}?store_id={store}"
    assert_problem(await shop.scenario.client.get(private), 404, "PRODUCT_MEDIA_NOT_FOUND")
    good(await delivery_post(shop, state, {"action": "archive"}))
    assert_problem(await shop.scenario.client.get(public), 404, "PRODUCT_MEDIA_NOT_FOUND")


def test_cess_conserves_total_with_inclusive_and_exclusive_pricing():
    parameters = {
        "rate_bps": 1800,
        "cess_bps": 200,
        "central_numerator": 900,
        "central_denominator": 1800,
        "profile_id": uuid4(),
        "profile_revision": 1,
        "classification_id": uuid4(),
    }
    inclusive = compute_tax(12000, inclusive=True, interstate=False, **parameters)
    assert (inclusive.taxable_paise, inclusive.tax_paise, inclusive.cess_paise) == (
        10000,
        2000,
        200,
    )
    assert inclusive.cgst_paise == inclusive.sgst_paise == 900
    exclusive = compute_tax(10000, inclusive=False, interstate=True, **parameters)
    assert (exclusive.gross_paise, exclusive.igst_paise, exclusive.cess_paise) == (12000, 1800, 200)


async def test_msg91_adapter_sends_only_approved_template_payload(monkeypatch):
    captured = []
    factory = httpx.AsyncClient

    def request_handler(request: httpx.Request):
        captured.append(request)
        return httpx.Response(200, json={"type": "success", "message": "mockrequest22"})

    def mock_client(**kwargs):
        return factory(transport=httpx.MockTransport(request_handler), **kwargs)

    monkeypatch.setattr(channels.httpx, "AsyncClient", mock_client)
    adapter = channels.Msg91SmsProvider("test-only-key-value", "WHITEC", 1)
    key = uuid4()
    result = await adapter.send("+919810000001", "approved_flow_fixture", {"VAR1": "WC-DEMO"}, key)
    assert result == "mockrequest22" and len(captured) == 1
    request = captured[0]
    assert request.method == "POST" and str(request.url) == "https://control.msg91.com/api/v5/flow"
    assert request.headers["authkey"] == "test-only-key-value"
    assert loads(request.content) == {
        "template_id": "approved_flow_fixture",
        "short_url": "0",
        "recipients": [{"mobiles": "919810000001", "VAR1": "WC-DEMO", "CRQID": key.hex}],
    }
    monkeypatch.setattr(settings, "notification_sms_provider", "local")
    monkeypatch.setattr(settings, "app_env", "production")
    assert channels.sms_provider() is None
    monkeypatch.setattr(settings, "notification_sms_provider", "msg91")
    monkeypatch.setattr(settings, "msg91_auth_key", SecretStr(""))
    assert channels.sms_provider() is None


async def test_offline_refund_uses_independent_payout_evidence(
    shop: Shop, payment_secret: str, picker: UUID, rider: UUID, call_desk, monkeypatch
):
    order, due = await door_order(shop, monkeypatch)
    route, revision, bag = await packed_with_rider(shop, payment_secret, picker, rider, order)
    await dispatch_bag(shop, route, revision, bag)
    good(await delivery_post(shop, route + "/cash-collection", {"amount_paise": due}), 201)
    good(await delivery_post(shop, route + "/failure", {"reason": "OPERATIONAL_EXCEPTION"}))
    opened = good(
        await shop.request(
            "POST",
            f"/orders/{order['id']}/support-cases",
            {
                "category": "REFUND",
                "message": "Cash collected before delivery was interrupted",
            },
        ),
        201,
    )
    scope = f"/v1/manager/stores/{shop.scenario.store}/support-cases/{opened['id']}"
    shop.scenario.actor = shop.scenario.checker
    reviewed = good(
        await delivery_post(
            shop,
            scope + "/state",
            {
                "expected_revision": opened["revision"],
                "state": "UNDER_REVIEW",
                "reason": "Checked collection",
            },
        )
    )
    approved = good(
        await delivery_post(
            shop,
            scope + "/refund",
            {
                "expected_revision": reviewed["revision"],
                "amount_paise": due,
                "reason": "Approved separately verified cash refund",
            },
        ),
        201,
    )
    assert approved["mode"] == "OFFLINE"
    evidence = scope + f"/offline-refunds/{approved['reference']}/payout-evidence"
    body = {"expected_revision": reviewed["revision"] + 1, "payout_reference": "PAYOUT_TEST_23031"}
    assert_problem(
        await delivery_post(shop, evidence, body), 403, "OFFLINE_REFUND_REQUIRES_SEPARATE_REVIEW"
    )
    shop.scenario.actor = shop.scenario.maker
    assert good(await delivery_post(shop, evidence, body))["mode"] == "OFFLINE"
    payment = good(await shop.request("GET", f"/orders/{order['id']}/payment"))
    assert (payment["status"], payment["offline_refunded_paise"]) == ("REFUNDED", due)
