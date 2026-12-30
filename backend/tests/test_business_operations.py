from asyncio import gather
from datetime import UTC, date, datetime, timedelta
from io import BytesIO
from json import loads
from uuid import UUID, uuid4

import httpx
import pytest
from PIL import Image
from pydantic import SecretStr
from sqlalchemy import select, text
from sqlalchemy.exc import DBAPIError
from test_commerce_foundation import ScopedSessions, Shop, _another_lot, good
from test_commerce_foundation import call_desk as commerce_call_desk
from test_commerce_foundation import payment_secret as commerce_payment_secret
from test_commerce_foundation import scenario as commerce_scenario
from test_commerce_foundation import shop as commerce_shop
from test_fulfilment import (
    claim_work,
    delivery_post,
    dispatch_bag,
    door_order,
    order_to_pick,
    pack_for_rider,
    packed_with_rider,
    path,
    post,
)
from test_fulfilment import delivery_codes as proof_codes
from test_fulfilment import picker as assigned_picker
from test_fulfilment import rider as assigned_rider
from test_ingestion import Data, _attach, _confirm, _review
from test_publication import assert_problem

from app.core.config import settings
from app.modules.catalogue import media
from app.modules.catalogue.models import ProductVersion
from app.modules.inventory.reconciliation import reconcile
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


async def approve_invoice_policy(shop: Shop) -> None:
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


async def prove_delivery(shop: Shop, route: str, delivery_codes: dict) -> dict:
    challenge = good(await delivery_post(shop, route + "/otp"), 202)
    return good(
        await delivery_post(
            shop,
            route + "/delivery-proof",
            {
                "challenge_id": challenge["challenge_id"],
                "code": delivery_codes[challenge["challenge_id"]],
            },
        )
    )


async def test_issued_invoice_and_credit_note_are_stable(
    shop: Shop, payment_secret: str, picker: UUID, rider: UUID, delivery_codes
):
    route, body, bag = await packed_with_rider(shop, payment_secret, picker, rider)
    active = await dispatch_bag(shop, route, body, bag)
    order_id = active["id"]
    await approve_invoice_policy(shop)
    shop.scenario.actor = shop.scenario.checker
    issue = f"/v1/manager/stores/{shop.scenario.store}/orders/{order_id}/invoice"
    assert_problem(await delivery_post(shop, issue), 409, "INVOICE_REQUIRES_VERIFIED_DELIVERY")
    shop.scenario.actor = rider
    await prove_delivery(shop, route, delivery_codes)
    shop.scenario.actor = shop.scenario.checker
    second_path, second_body, second_bag = await packed_with_rider(
        shop, payment_secret, picker, rider
    )
    second_order = await dispatch_bag(shop, second_path, second_body, second_bag)
    await prove_delivery(shop, second_path, delivery_codes)
    shop.scenario.actor = shop.scenario.checker
    second_issue = issue.replace(order_id, second_order["id"])
    first, retry, other = await gather(
        delivery_post(shop, issue), delivery_post(shop, issue), delivery_post(shop, second_issue)
    )
    invoice = good(first, 201)
    assert invoice == good(retry, 201)
    assert sorted(int(row["number"].rsplit("-", 1)[-1]) for row in (invoice, good(other, 201))) == [
        1,
        2,
    ]
    document = good(await shop.request("GET", f"/orders/{order_id}/invoice"))
    assert invoice["total_paise"] == document["total_paise"]
    assert_problem(
        await shop.request("GET", f"/orders/{order_id}/invoice", customer=1), 404, "ORDER_NOT_FOUND"
    )
    printable = await shop.request("GET", f"/orders/{order_id}/invoice/print")
    assert printable.status_code == 200 and "&lt;Office&gt;" in printable.text
    assert 'alt="White Cloud Supermarket"' in printable.text
    assert 'src="data:image/png;base64,' in printable.text
    assert printable.headers["cache-control"] == "private, no-store"
    case = good(
        await shop.request(
            "POST",
            f"/orders/{order_id}/support-cases",
            {"category": "PAYMENT", "message": "Request a reviewed adjustment after delivery"},
        ),
        201,
    )
    support = f"/v1/manager/stores/{shop.scenario.store}/support-cases/{case['id']}"
    reviewed = good(
        await delivery_post(
            shop,
            support + "/state",
            {
                "expected_revision": case["revision"],
                "state": "UNDER_REVIEW",
                "reason": "Verified delivery and requested adjustment",
            },
        )
    )
    refund = good(
        await delivery_post(
            shop,
            support + "/refund",
            {
                "expected_revision": reviewed["revision"],
                "amount_paise": 300,
                "reason": "Approved customer adjustment",
            },
        ),
        201,
    )
    assert (
        await process_refunds(ScopedSessions(shop.sessions), LocalHostedProvider(payment_secret))
        == 1
    )
    credits = f"/v1/manager/stores/{shop.scenario.store}/invoices/{invoice['id']}/credit-notes"
    adjustment = {
        "refund_id": refund["reference"],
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
    resolved = good(
        await delivery_post(
            shop,
            support + "/state",
            {
                "expected_revision": reviewed["revision"] + 1,
                "state": "RESOLVED",
                "reason": "Refund confirmed and credit note issued",
            },
        )
    )
    assert resolved["state"] == "RESOLVED"
    assert good(await shop.request("GET", f"/orders/{order_id}/invoice")) == document
    async with shop.sessions() as db:
        report = await reconcile(
            db, shop.scenario.store, datetime.now(UTC), "Asia/Kolkata", uuid4()
        )
        assert report.findings == []
        with pytest.raises(DBAPIError):
            async with db.begin_nested():
                await db.execute(
                    text("UPDATE invoices SET total_paise = total_paise + 1 WHERE id = :id"),
                    {"id": UUID(invoice["id"])},
                )


async def test_online_order_from_ingestion_to_invoice_and_reconciliation(
    shop: Shop, payment_secret: str, picker: UUID, rider: UUID, delivery_codes
):
    store = shop.scenario
    store.actor = store.receiver
    intake = Data(
        client=store.client,
        store=store.store,
        other=store.other_store,
        receiver=store.receiver,
        manager=store.checker,
        picker=picker,
        evidence=store.evidence["LABEL"],
        other_evidence=store.evidence["PRODUCT"],
        supplier=store.supplier,
        actor=store.receiver,
    )
    async with shop.sessions() as db:
        original = await db.get(ProductVersion, store.version)
        tax = str(original.tax_classification_id)
    draft = good(await intake.request("POST", "/v1/staff/ingestion/drafts", intake.draft_body()))
    base = f"/v1/staff/ingestion/drafts/{draft['id']}"
    revision = await _attach(intake, base, draft["revision"])
    fields = {
        "name": "Lifecycle cleaner",
        "brand": "Fixture",
        "category_id": str(store.category),
        "tax_classification_id": tax,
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
                "fields": [{"field": name, "value": value} for name, value in fields.items()],
            },
        )
    )
    revision = edited["revision"]
    for candidate in (await intake.comparison(draft["id"]))["observations"]:
        revision = await _confirm(intake, base, revision, candidate)
    revision = await _review(intake, base, revision)
    submission = good(
        await intake.request("POST", base + "/submit", {"expected_revision": revision})
    )
    assert submission["created_version"]
    store.version = UUID(submission["draft"]["submitted_version_id"])
    async with shop.sessions() as db:
        store.sku = (await db.get(ProductVersion, store.version)).sku_id
    store.actor = store.checker
    good(await store.approve())
    good(await store.verify_product())
    store.actor = store.receiver
    receipt = good(
        await delivery_post(
            shop,
            "/v1/staff/receipts",
            {
                "store_id": str(store.store),
                "supplier_id": str(store.supplier),
                "client_event_id": str(uuid4()),
                "lines": [
                    {
                        "product_version_id": str(store.version),
                        "bin_id": str(store.bin_id),
                        "batch_no": "LIFECYCLE",
                        "expires_on": (date.today() + timedelta(days=30)).isoformat(),
                        "pack_mrp_paise": 5000,
                        "quantity": 2,
                    }
                ],
            },
        ),
        201,
    )
    store.lot = UUID(receipt["lot_ids"][0])
    store.actor = store.checker
    verified = good(await store.lot_action("verify"))
    good(await store.lot_action("release", verified["decision_id"]))
    good(await store.command(f"/manager/prices/{store.version}", store.price_body()))
    good(await store.command(f"/manager/listings/{store.version}/enable", {"expected_revision": 1}))

    route, body, bag = await packed_with_rider(shop, payment_secret, picker, rider)
    dispatched = await dispatch_bag(shop, route, body, bag)
    delivered = await prove_delivery(shop, route, delivery_codes)
    assert delivered["status"] == "DELIVERED"
    await approve_invoice_policy(shop)
    store.actor = store.checker
    invoice = good(
        await delivery_post(
            shop, f"/v1/manager/stores/{store.store}/orders/{dispatched['id']}/invoice"
        ),
        201,
    )
    saved_order = good(await shop.request("GET", f"/orders/{dispatched['id']}"))
    assert invoice["total_paise"] == saved_order["payable_paise"]
    async with shop.sessions() as db:
        report = await reconcile(db, store.store, datetime.now(UTC), "Asia/Kolkata", uuid4())
        assert report.findings == []


async def test_partial_shortage_finishes_delivery_invoice_and_refund(
    shop: Shop, payment_secret: str, picker: UUID, rider: UUID, delivery_codes
):
    missing = await _another_lot(shop, qty=1)
    order = await order_to_pick(shop, payment_secret, quantity=13)
    original = good(await shop.request("GET", f"/orders/{order['id']}"))
    shop.scenario.actor = picker
    route, work, body = await claim_work(shop, order)
    allocation = next(row for row in work["allocations"] if row["lot_id"] == str(missing))
    report = good(
        await post(
            shop,
            route + "/short-picks",
            body
            | {
                "allocation_id": allocation["id"],
                "lot_id": allocation["lot_id"],
                "bin_id": allocation["bin_id"],
                "reason": "MISSING",
            },
        ),
        201,
    )
    shop.scenario.actor = shop.scenario.checker
    good(
        await post(
            shop,
            route + f"/short-picks/{report['id']}/cancel",
            {
                "expected_revision": work["order_revision"] + 1,
            },
        )
    )
    assert (
        await process_refunds(ScopedSessions(shop.sessions), LocalHostedProvider(payment_secret))
        == 1
    )
    shop.scenario.actor = picker
    work = good(await shop.scenario.client.get(path(shop) + route))
    [remaining] = work["allocations"]
    route, body, bag = await pack_for_rider(
        shop,
        route,
        work,
        body
        | {
            "expected_revision": work["order_revision"],
            "allocation_id": remaining["id"],
            "lot_id": remaining["lot_id"],
            "bin_id": remaining["bin_id"],
        },
        picker,
        rider,
    )
    await dispatch_bag(shop, route, body, bag)
    await prove_delivery(shop, route, delivery_codes)
    await approve_invoice_policy(shop)
    shop.scenario.actor = shop.scenario.checker
    issue = f"/v1/manager/stores/{shop.scenario.store}/orders/{order['id']}/invoice"
    invoice = good(await delivery_post(shop, issue), 201)
    document = good(await shop.request("GET", f"/orders/{order['id']}/invoice"))
    assert document["lines"][0]["quantity"] == 12
    assert invoice["total_paise"] == original["payable_paise"] - 4500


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
        await shop.scenario.client.get(public + "&size=400"), 404, "PRODUCT_MEDIA_NOT_FOUND"
    )
    # Managers can publish reviewed marketing copies directly, or approve first.
    shop.scenario.actor = shop.scenario.receiver
    for action in ("approve", "publish"):
        denied = await delivery_post(shop, state, {"action": action})
        assert denied.status_code == 403
    assert_problem(await shop.scenario.client.get(public), 404, "PRODUCT_MEDIA_NOT_FOUND")
    shop.scenario.actor = shop.scenario.maker
    assert good(await delivery_post(shop, state, {"action": "publish"}))["state"] == "PUBLISHED"
    assert (await shop.scenario.client.get(public)).status_code == 200
    good(await delivery_post(shop, state, {"action": "archive"}))
    assert_problem(await shop.scenario.client.get(public), 404, "PRODUCT_MEDIA_NOT_FOUND")
    uploaded = good(await upload("image/png"), 201)
    public = f"/v1/catalogue/media/{uploaded['id']}?store_id={store}"
    state = f"/v1/manager/stores/{store}/media/{uploaded['id']}/state"
    shop.scenario.actor = shop.scenario.checker
    good(await delivery_post(shop, state, {"action": "approve"}))
    assert_problem(await shop.scenario.client.get(public), 404, "PRODUCT_MEDIA_NOT_FOUND")
    good(await delivery_post(shop, state, {"action": "publish"}))
    served = await shop.scenario.client.get(public)
    assert served.status_code == 200 and served.headers["content-type"] == "image/webp"
    for size in (200, 400, 600, 1200):
        preview = await shop.scenario.client.get(f"{public}&size={size}")
        assert preview.status_code == 200
        with Image.open(BytesIO(preview.content)) as picture:
            assert picture.size == (size, size)
            assert picture.getpixel((0, 0))[0] > 230
            assert picture.getpixel((size // 2, size // 2))[2] > 200
    assert (await shop.scenario.client.get(public + "&size=4000")).status_code == 422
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


@pytest.mark.parametrize("above_limit", [False, True])
async def test_offline_refund_payout_authority(
    shop: Shop, payment_secret: str, picker: UUID, rider: UUID, call_desk, monkeypatch, above_limit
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
    monkeypatch.setattr(settings, "payment_manager_refund_limit_paise", due - int(above_limit))
    if above_limit:
        shop.scenario.actor = shop.scenario.admin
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
    pending = good(await shop.scenario.client.get(scope))
    assert pending["payout_requires_other_operator"] is False
    assert pending["refund_status"] == "PAYOUT_REQUIRED"
    key = uuid4()
    result = good(await delivery_post(shop, evidence, body, key))
    assert result["mode"] == "OFFLINE"
    assert good(await delivery_post(shop, evidence, body, key)) == result
    shop.scenario.actor = shop.scenario.admin
    detail = good(await shop.scenario.client.get(scope))
    assert detail["payout_same_operator"] is True
    assert detail["payout_reference"] == body["payout_reference"]
    assert detail["payout_recorded_at"]
    assert_problem(
        await delivery_post(shop, evidence, {**body, "expected_revision": detail["revision"]}),
        409, "OFFLINE_REFUND_ALREADY_SETTLED",
    )
    own = good(await shop.request("GET", f"/customer/support-cases/{opened['id']}"))
    assert own["refund_status"] == "SETTLED"
    assert "payout_reference" not in own
    payment = good(await shop.request("GET", f"/orders/{order['id']}/payment"))
    assert (payment["status"], payment["offline_refunded_paise"]) == ("REFUNDED", due)
