from datetime import UTC, datetime, timedelta
from hmac import digest
from json import dumps
from uuid import uuid4

import pytest

from app.core.problems import CommandProblem
from app.modules.payments.razorpay import RazorpayTestProvider

SECRET = "payment-provider-tests-secret"
ACCOUNT = "acc_local_fixture"


def adapter() -> RazorpayTestProvider:
    return RazorpayTestProvider("rzp_test_fixture", "test-placeholder", ACCOUNT, SECRET)


def test_razorpay_notice_checks_original_bytes_merchant_and_capture_relationship():
    attempt = uuid4()
    event = {
        "account_id": ACCOUNT,
        "event": "payment_link.paid",
        "payload": {
            "payment": {
                "entity": {
                    "id": "pay_fixture",
                    "order_id": "order_fixture",
                    "amount": 3210,
                    "currency": "INR",
                    "status": "captured",
                    "captured": True,
                }
            },
            "payment_link": {
                "entity": {
                    "id": "plink_fixture",
                    "order_id": "order_fixture",
                    "currency": "INR",
                    "reference_id": attempt.hex,
                }
            },
        },
    }
    original = dumps(event, indent=2).encode()
    signature = digest(SECRET.encode(), original, "sha256").hex()
    provider = adapter()
    notice = provider.verify_notice(original, signature, "event_fixture")
    assert notice.capture.attempt_id == attempt
    assert notice.capture.payment_id == "pay_fixture"
    with pytest.raises(CommandProblem, match="INVALID_PAYMENT_SIGNATURE"):
        provider.verify_notice(dumps(event).encode(), signature, "event_fixture")

    event["account_id"] = "acc_another_fixture"
    wrong_merchant = dumps(event).encode()
    with pytest.raises(CommandProblem, match="PAYMENT_MERCHANT_MISMATCH"):
        provider.verify_notice(
            wrong_merchant, digest(SECRET.encode(), wrong_merchant, "sha256").hex(), "event_fixture"
        )

    event["account_id"] = ACCOUNT
    event["payload"]["payment"]["entity"]["order_id"] = "order_unrelated"
    unbound = dumps(event).encode()
    with pytest.raises(CommandProblem, match="INVALID_PAYMENT_EVENT"):
        provider.verify_notice(
            unbound, digest(SECRET.encode(), unbound, "sha256").hex(), "event_fixture"
        )


async def test_razorpay_hosted_link_reuses_reference_and_refund_reuses_idempotency(monkeypatch):
    provider = adapter()
    attempt_id = uuid4()
    request_id = uuid4()
    expires = datetime.now(UTC) + timedelta(minutes=10)
    amount = 9400
    link = {
        "reference_id": attempt_id.hex,
        "id": "plink_fixture",
        "short_url": "https://rzp.io/rzp/fixture",
        "amount": amount,
        "currency": "INR",
        "expire_by": int(expires.timestamp()),
        "accept_partial": False,
    }
    requests = []

    async def request(method, path, **kwargs):
        requests.append((method, path, kwargs))
        if method == "GET" and path == "/v1/payment_links":
            found = [] if len(requests) == 1 else [link]
            return {"payment_links": found}
        if method == "POST" and path == "/v1/payment_links":
            return link
        if path == "/v1/payment_links/plink_fixture":
            return link | {
                "payments": [{"payment_id": "pay_fixture", "amount": amount, "status": "captured"}]
            }
        return {
            "id": "rfnd_fixture",
            "payment_id": "pay_fixture",
            "amount": 100,
            "currency": "INR",
            "status": "processed",
        }

    monkeypatch.setattr(provider, "_request", request)
    initial = await provider.hosted_link(attempt_id, amount, expires)
    assert await provider.hosted_link(attempt_id, amount, expires) == initial
    assert requests[0][2]["params"] == {"reference_id": attempt_id.hex}
    assert requests[1][2]["json"]["notify"] == {"sms": False, "email": False}
    found = await provider.lookup_captures(attempt_id, initial.remote_id)
    assert [(record.payment_id, record.amount_paise) for record in found] == [
        ("pay_fixture", amount)
    ]
    submitted = await provider.create_refund("pay_fixture", 100, request_id)
    assert requests[-1][2]["headers"]["X-Refund-Idempotency"] == str(request_id)
    assert await provider.lookup_refund("pay_fixture", submitted.id) == submitted
