import asyncio
import logging
import smtplib
from dataclasses import dataclass
from email.message import EmailMessage
from typing import Protocol
from uuid import UUID

import httpx

from app.core.config import settings
from app.modules.identity.customer_otp import OtpDeliveryError, OtpSender

logger = logging.getLogger(__name__)


async def deliver_local_mailpit(
    subject: str, body: str, recipient: str = "dev@whitecloud.local"
) -> None:
    """Relay local simulated SMS/payment notices to Mailpit for zero-cost testing."""
    host = settings.local_mailpit_host
    if settings.app_env not in {"local", "test"} or not host:
        return
    message = EmailMessage()
    message["From"] = "White Cloud Local <noreply@whitecloud.local>"
    message["To"] = recipient
    message["Subject"] = subject
    message.set_content(body)

    def _send() -> None:
        with smtplib.SMTP(host, settings.local_mailpit_port, timeout=1.5) as client:
            client.send_message(message)

    try:
        await asyncio.to_thread(_send)
    except (OSError, smtplib.SMTPException) as error:
        logger.warning(
            "Local Mailpit delivery failed (%s:%s): %s", host, settings.local_mailpit_port, error
        )


class NotificationFailure(Exception):
    def __init__(self, code: str, *, retryable: bool):
        super().__init__(code)
        self.code = code
        self.retryable = retryable


class SmsProvider(Protocol):
    name: str

    async def send(
        self, phone: str, template: str, variables: dict[str, str], request_id: UUID
    ) -> str: ...


class EmailProvider(Protocol):
    async def send(
        self, email: str, template: str, variables: dict[str, str], request_id: UUID
    ) -> str: ...


class PushProvider(Protocol):
    async def send(
        self, device_token: str, template: str, variables: dict[str, str], request_id: UUID
    ) -> str: ...


class LocalSmsProvider:
    name = "local"

    async def send(
        self, phone: str, template: str, variables: dict[str, str], request_id: UUID
    ) -> str:
        logger.info(
            "Local SMS dispatched template=%s phone=%s request_id=%s", template, phone, request_id
        )
        lines = [
            f"Phone: {phone}",
            f"Template: {template}",
            f"Request ID: {request_id}",
            "",
            *[f"{key}: {value}" for key, value in sorted(variables.items())],
        ]
        await deliver_local_mailpit(
            subject=f"[Local SMS] {template} -> {phone}",
            body="\n".join(lines),
            recipient=f"{phone.lstrip('+') or 'customer'}@sms.whitecloud.local",
        )
        return request_id.hex


class FailingSmsProvider:
    name = "local"

    async def send(
        self, phone: str, template: str, variables: dict[str, str], request_id: UUID
    ) -> str:
        raise NotificationFailure("LOCAL_NOTIFICATION_FAILURE", retryable=True)


class Msg91SmsProvider:
    name = "msg91"

    def __init__(self, auth_key: str, sender_header: str, timeout: float):
        self._auth_key = auth_key
        self.sender_header = sender_header
        self._timeout = timeout

    async def send(
        self, phone: str, template: str, variables: dict[str, str], request_id: UUID
    ) -> str:
        try:
            async with httpx.AsyncClient(timeout=self._timeout, trust_env=False) as client:
                response = await client.post(
                    "https://control.msg91.com/api/v5/flow",
                    headers={"authkey": self._auth_key, "accept": "application/json"},
                    json={
                        "template_id": template,
                        "short_url": "0",
                        "recipients": [
                            {
                                "mobiles": phone.removeprefix("+"),
                                **variables,
                                "CRQID": request_id.hex,
                            }
                        ],
                    },
                )
        except (httpx.ConnectError, httpx.ConnectTimeout):
            raise NotificationFailure("SMS_CONNECTION_FAILED", retryable=True) from None
        except httpx.HTTPError:
            raise NotificationFailure("SMS_SUBMISSION_UNCERTAIN", retryable=False) from None
        if response.status_code == 429:
            raise NotificationFailure("SMS_RATE_LIMITED", retryable=True)
        try:
            payload = response.json()
        except ValueError:
            raise NotificationFailure("SMS_RESPONSE_UNVERIFIED", retryable=False) from None
        reference = payload.get("message") if isinstance(payload, dict) else None
        if (
            response.status_code != 200
            or not isinstance(payload, dict)
            or payload.get("type") != "success"
            or not isinstance(reference, str)
            or not reference.isascii()
            or not reference.isalnum()
            or len(reference) > 128
        ):
            raise NotificationFailure("SMS_SUBMISSION_NOT_CONFIRMED", retryable=False)
        return reference


def sms_provider() -> SmsProvider | None:
    mode = settings.notification_sms_provider
    if mode == "local" and settings.app_env in {"local", "test"}:
        return LocalSmsProvider()
    key, sender = settings.msg91_auth_key, settings.msg91_sender_header
    if mode == "msg91" and key and key.get_secret_value() and sender:
        return Msg91SmsProvider(key.get_secret_value(), sender, settings.msg91_timeout_seconds)
    return None


@dataclass(frozen=True)
class SmsOtpSender:
    provider: SmsProvider
    template: str

    async def send_code(self, *, phone_e164: str, code: str, message_id: UUID) -> None:
        try:
            await self.provider.send(phone_e164, self.template, {"VAR1": code}, message_id)
        except NotificationFailure:
            raise OtpDeliveryError from None


def otp_sender(template: str | None) -> OtpSender | None:
    provider = sms_provider()
    if not template or provider is None:
        return None
    return SmsOtpSender(provider, template)


@dataclass(frozen=True)
class SmsPaymentLinkSender:
    provider: SmsProvider
    template: str

    async def submit(self, phone: str, hosted_url: str, message_id: UUID) -> None:
        from app.core.problems import CommandProblem

        try:
            await self.provider.send(phone, self.template, {"VAR1": hosted_url}, message_id)
        except NotificationFailure as error:
            raise CommandProblem(503, error.code) from None
