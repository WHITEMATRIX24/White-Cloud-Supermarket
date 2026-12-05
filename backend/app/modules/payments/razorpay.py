from datetime import UTC, datetime
from json import loads
from urllib.parse import urlsplit
from uuid import UUID

import httpx
from pydantic import TypeAdapter, ValidationError

from app.core.problems import CommandProblem
from app.modules.payments.providers import (
    AttemptNotice,
    CaptureNotice,
    DynamicUpiCapture,
    DynamicUpiQr,
    HostedLink,
    ProviderNotice,
    RefundObservation,
    RemoteId,
    verify_signature,
)

_remote_id = TypeAdapter(RemoteId)


class RazorpayTestProvider:
    name = "razorpay"

    def __init__(self, key_id: str, key_secret: str, account_id: str, webhook_secret: str):
        self._auth = (key_id, key_secret)
        self._account_id = account_id
        self._webhook_secret = webhook_secret.encode()

    async def _request(self, method: str, path: str, **kwargs) -> dict:
        try:
            async with httpx.AsyncClient(
                base_url="https://api.razorpay.com",
                auth=self._auth,
                timeout=5,
                trust_env=False,
            ) as client:
                response = await client.request(method, path, **kwargs)
                response.raise_for_status()
                body = response.json()
        except (httpx.HTTPError, ValueError):
            raise CommandProblem(503, "PAYMENT_PROVIDER_UNAVAILABLE") from None
        if not isinstance(body, dict):
            raise CommandProblem(502, "INVALID_PAYMENT_PROVIDER_RESPONSE")
        return body

    async def hosted_link(
        self, attempt_id: UUID, amount_paise: int, expires_at: datetime
    ) -> HostedLink:
        reference = attempt_id.hex
        deadline = int(expires_at.timestamp())
        collection = await self._request(
            "GET", "/v1/payment_links", params={"reference_id": reference}
        )
        items = collection.get("payment_links", collection.get("items"))
        if not isinstance(items, list) or len(items) > 1:
            raise CommandProblem(502, "INVALID_PAYMENT_PROVIDER_RESPONSE")
        link = (
            items[0]
            if items
            else await self._request(
                "POST",
                "/v1/payment_links",
                json={
                    "amount": amount_paise,
                    "currency": "INR",
                    "reference_id": reference,
                    "description": "White Cloud supermarket order",
                    "expire_by": deadline,
                    "accept_partial": False,
                    "notify": {"sms": False, "email": False},
                    "reminder_enable": False,
                },
            )
        )
        try:
            url = urlsplit(link["short_url"])
            valid = (
                link["reference_id"] == reference
                and link["amount"] == amount_paise
                and link["currency"] == "INR"
                and link["expire_by"] == deadline
                and link["accept_partial"] is False
                and url.scheme == "https"
                and url.netloc in {"rzp.io", "rzp.in"}
                and _remote_id.validate_python(link["id"]).startswith("plink_")
                and len(link["short_url"]) <= 512
            )
        except (KeyError, TypeError, ValueError):
            valid = False
        if not valid:
            raise CommandProblem(502, "INVALID_PAYMENT_PROVIDER_RESPONSE")
        return HostedLink(link["id"], link["short_url"])

    def verify_notice(
        self, body: bytes, signature: str, event_id: str | None = None
    ) -> ProviderNotice:
        verify_signature(self._webhook_secret, body, signature)
        try:
            event = loads(body)
            if event["account_id"] != self._account_id:
                raise CommandProblem(403, "PAYMENT_MERCHANT_MISMATCH")
            kind = event["event"]
            capture = None
            attempt = None
            event_type = "OTHER"
            if kind in ("payment_link.paid", "payment_link.partially_paid"):
                payload = event["payload"]
                link = payload["payment_link"]["entity"]
                payment = payload["payment"]["entity"]
                if (
                    payment["status"] != "captured"
                    or payment["captured"] is not True
                    or payment["order_id"] != link["order_id"]
                    or payment["currency"] != link["currency"]
                ):
                    raise CommandProblem(400, "INVALID_PAYMENT_EVENT")
                capture = CaptureNotice(
                    attempt_id=UUID(hex=link["reference_id"]),
                    link_id=link["id"],
                    payment_id=payment["id"],
                    amount_paise=payment["amount"],
                    currency=payment["currency"],
                )
                event_type = "CAPTURED"
            elif kind in ("payment_link.expired", "payment_link.cancelled"):
                link = event["payload"]["payment_link"]["entity"]
                attempt = AttemptNotice(
                    attempt_id=UUID(hex=link["reference_id"]), link_id=link["id"]
                )
                event_type = "EXPIRED"
            return ProviderNotice(
                event_id=event_id, event_type=event_type, capture=capture, attempt=attempt
            )
        except (AttributeError, KeyError, TypeError, ValueError):
            raise CommandProblem(400, "INVALID_PAYMENT_EVENT") from None

    async def lookup_captures(self, attempt_id: UUID, link_id: str) -> list[CaptureNotice]:
        link = await self._request("GET", f"/v1/payment_links/{link_id}")
        try:
            if link["id"] != link_id or link["reference_id"] != attempt_id.hex:
                raise CommandProblem(502, "PAYMENT_LINK_MISMATCH")
            return [
                CaptureNotice(
                    attempt_id=attempt_id,
                    link_id=link_id,
                    payment_id=payment["payment_id"],
                    amount_paise=payment["amount"],
                    currency=link["currency"],
                )
                for payment in link["payments"] or []
                if payment["status"] == "captured"
            ]
        except (KeyError, TypeError, ValidationError):
            raise CommandProblem(502, "INVALID_PAYMENT_PROVIDER_RESPONSE") from None

    async def create_refund(
        self, payment_id: str, amount: int, request_id: UUID
    ) -> RefundObservation:
        result = await self._request(
            "POST",
            f"/v1/payments/{payment_id}/refund",
            json={"amount": amount, "receipt": request_id.hex, "speed": "normal"},
            headers={"X-Refund-Idempotency": str(request_id)},
        )
        return _refund(result)

    async def lookup_refund(self, payment_id: str, refund_id: str) -> RefundObservation:
        return _refund(await self._request("GET", f"/v1/payments/{payment_id}/refunds/{refund_id}"))

    async def create_fixed_qr(
        self, collection_reference: UUID, amount_paise: int, expires_at: datetime
    ) -> DynamicUpiQr:
        expected_expiry = int(expires_at.timestamp())
        row = await self._request(
            "POST",
            "/v1/payments/qr_codes",
            json={
                "type": "upi_qr",
                "usage": "single_use",
                "fixed_amount": True,
                "payment_amount": amount_paise,
                "close_by": expected_expiry,
                "notes": {"collection_reference": collection_reference.hex},
            },
        )
        try:
            remote_id = _remote_id.validate_python(row["id"])
            image = urlsplit(row["image_url"])
            valid = (
                row["payment_amount"] == amount_paise
                and row["fixed_amount"] is True
                and row["usage"] == "single_use"
                and row["close_by"] == expected_expiry
                and remote_id.startswith("qr_")
                and image.scheme == "https"
                and image.netloc in {"cdn.razorpay.com", "rzp.io", "rzp.in"}
                and len(row["image_url"]) <= 512
            )
        except (KeyError, TypeError, ValueError):
            valid = False
        if not valid:
            raise CommandProblem(502, "INVALID_UPI_PROVIDER_RESPONSE")
        return DynamicUpiQr(
            remote_id, row["image_url"], datetime.fromtimestamp(expected_expiry, UTC)
        )

    async def lookup_qr_capture(self, qr_id: str) -> DynamicUpiCapture | None:
        collection = await self._request("GET", f"/v1/payments/qr_codes/{qr_id}/payments")
        try:
            successful = [item for item in collection["items"] if item["status"] == "captured"]
            if len(successful) > 1:
                raise CommandProblem(409, "DELIVERY_UPI_RECONCILIATION_REQUIRED")
            if not successful:
                return None
            item = successful[0]
            if item["captured"] is not True or item["method"] != "upi":
                raise CommandProblem(409, "DELIVERY_UPI_RECONCILIATION_REQUIRED")
            return DynamicUpiCapture(
                qr_id=qr_id,
                payment_id=item["id"],
                amount_paise=item["amount"],
                currency=item["currency"],
            )
        except (KeyError, TypeError, ValidationError):
            raise CommandProblem(502, "INVALID_UPI_PROVIDER_RESPONSE") from None


def _refund(result: dict) -> RefundObservation:
    try:
        return RefundObservation.model_validate(result)
    except ValidationError:
        raise CommandProblem(502, "INVALID_PAYMENT_PROVIDER_RESPONSE") from None
