from dataclasses import dataclass
from datetime import datetime
from hmac import compare_digest, digest
from typing import Annotated, Literal, Protocol
from uuid import UUID

from pydantic import BaseModel, Field, StringConstraints, ValidationError

from app.core.config import settings
from app.core.problems import CommandProblem

RemoteId = Annotated[str, StringConstraints(pattern=r"^[A-Za-z0-9_-]{1,96}$")]


@dataclass(frozen=True)
class HostedLink:
    remote_id: str
    url: str


class RefundObservation(BaseModel):
    id: RemoteId
    payment_id: RemoteId
    amount: Annotated[int, Field(strict=True, gt=0)]
    currency: Annotated[str, StringConstraints(pattern=r"^[A-Z]{3}$")]
    status: Literal["pending", "processed", "failed"]


class AttemptNotice(BaseModel):
    attempt_id: UUID
    link_id: RemoteId


class CaptureNotice(AttemptNotice):
    payment_id: RemoteId
    amount_paise: Annotated[int, Field(strict=True, gt=0, le=10**12)]
    currency: Annotated[str, StringConstraints(pattern=r"^[A-Z]{3}$")]


class ProviderNotice(BaseModel):
    event_id: RemoteId
    event_type: Literal["CAPTURED", "FAILED", "EXPIRED", "OTHER"]
    capture: CaptureNotice | None = None
    attempt: AttemptNotice | None = None


@dataclass(frozen=True)
class DynamicUpiQr:
    remote_id: str
    image_url: str
    expires_at: datetime


class DynamicUpiCapture(BaseModel):
    qr_id: RemoteId
    payment_id: RemoteId
    amount_paise: Annotated[int, Field(strict=True, gt=0)]
    currency: Literal["INR"]


class DynamicUpiProvider(Protocol):
    async def create_fixed_qr(
        self, collection_reference: UUID, amount_paise: int, expires_at: datetime
    ) -> DynamicUpiQr: ...

    async def lookup_qr_capture(self, qr_id: str) -> DynamicUpiCapture | None: ...


class HostedPaymentProvider(Protocol):
    name: str

    async def hosted_link(
        self, attempt_id: UUID, amount_paise: int, expires_at: datetime
    ) -> HostedLink: ...

    def verify_notice(
        self, body: bytes, signature: str, event_id: str | None = None
    ) -> ProviderNotice: ...

    async def create_refund(
        self, payment_id: str, amount: int, request_id: UUID
    ) -> RefundObservation: ...

    async def lookup_refund(self, payment_id: str, refund_id: str) -> RefundObservation: ...

    async def lookup_captures(self, attempt_id: UUID, link_id: str) -> list[CaptureNotice]: ...


def verify_signature(secret: bytes, body: bytes, signature: str) -> None:
    expected = digest(secret, body, "sha256").hex().encode()
    if not compare_digest(expected, signature.encode()):
        raise CommandProblem(401, "INVALID_PAYMENT_SIGNATURE")


class LocalHostedProvider:
    name = "local"

    def __init__(self, webhook_secret: str):
        self._webhook_secret = webhook_secret.encode()

    async def hosted_link(
        self, attempt_id: UUID, amount_paise: int, expires_at: datetime
    ) -> HostedLink:
        remote_id = f"plink_{attempt_id.hex}"
        if settings.app_env == "local" and settings.local_mailpit_host:
            from app.modules.notifications.providers import deliver_local_mailpit

            rupees = amount_paise / 100
            body = "\n".join(
                [
                    "A local test checkout attempt was created.",
                    "",
                    f"Attempt ID: {attempt_id}",
                    f"Link ID: {remote_id}",
                    f"Amount: Rs {rupees:.2f} ({amount_paise} paise)",
                    f"Expires At: {expires_at.isoformat()}",
                    "",
                    "To simulate a captured payment locally (no cost), run:",
                    (
                        "docker compose exec -T api python scripts/local_pay.py "
                        f"{attempt_id} --outcome CAPTURED"
                    ),
                ]
            )
            await deliver_local_mailpit(
                subject=f"[Local Checkout] {remote_id} (Rs {rupees:.2f})",
                body=body,
                recipient="payments@whitecloud.local",
            )
        return HostedLink(remote_id, f"https://checkout.example.invalid/{remote_id}")

    def verify_notice(
        self, body: bytes, signature: str, event_id: str | None = None
    ) -> ProviderNotice:
        verify_signature(self._webhook_secret, body, signature)
        try:
            notice = ProviderNotice.model_validate_json(body)
        except ValidationError:
            raise CommandProblem(400, "INVALID_PAYMENT_EVENT") from None
        if (notice.event_type == "CAPTURED") != (notice.capture is not None):
            raise CommandProblem(400, "INVALID_PAYMENT_EVENT")
        return notice

    async def create_refund(
        self, payment_id: str, amount: int, request_id: UUID
    ) -> RefundObservation:
        return RefundObservation(
            id=f"rfnd_{request_id.hex}",
            payment_id=payment_id,
            amount=amount,
            currency="INR",
            status="processed",
        )

    async def lookup_refund(self, payment_id: str, refund_id: str) -> RefundObservation:
        raise CommandProblem(503, "LOCAL_REFUND_OBSERVATION_UNAVAILABLE")

    async def lookup_captures(self, attempt_id: UUID, link_id: str) -> list[CaptureNotice]:
        return []


def configured_provider() -> HostedPaymentProvider:
    secret = settings.checkout_payment_webhook_secret
    if (
        settings.app_env not in {"local", "test"}
        or not secret
        or len(secret.get_secret_value()) < 32
    ):
        raise CommandProblem(503, "PAYMENT_PROVIDER_DISABLED")
    if settings.checkout_payment_provider == "local":
        return LocalHostedProvider(secret.get_secret_value())
    if settings.checkout_payment_provider == "razorpay_test":
        from app.modules.payments.razorpay import RazorpayTestProvider

        key_id = settings.checkout_razorpay_test_key_id
        account_id = settings.checkout_razorpay_test_account_id
        key_secret = settings.checkout_razorpay_test_key_secret
        if key_id and key_id.startswith("rzp_test_") and account_id and key_secret:
            return RazorpayTestProvider(
                key_id, key_secret.get_secret_value(), account_id, secret.get_secret_value()
            )
    raise CommandProblem(503, "PAYMENT_PROVIDER_DISABLED")
