"""Simulate a signed LocalHostedProvider webhook event in local development."""

import argparse
import asyncio
import json
import sys
from hmac import digest
from uuid import UUID, uuid4

import httpx
from sqlalchemy import desc, select

from app.core.config import settings
from app.db.session import SessionFactory, engine
from app.modules.orders.models import Order
from app.modules.payments.models import PaymentAttempt


async def _load_attempt(
    attempt_id: UUID | None, *, latest: bool
) -> tuple[UUID, str, int]:
    try:
        async with SessionFactory() as session:
            stmt = (
                select(PaymentAttempt, Order.payable_paise)
                .join(Order, Order.id == PaymentAttempt.order_id)
                .where(PaymentAttempt.provider == "local")
            )
            if attempt_id is not None:
                stmt = stmt.where(PaymentAttempt.id == attempt_id)
            elif latest:
                stmt = stmt.where(PaymentAttempt.state == "OPEN").order_by(
                    desc(PaymentAttempt.created_at)
                )
            row = (await session.execute(stmt.limit(1))).first()
            if row is None:
                raise SystemExit("No matching open local payment attempt found.")
            attempt, payable_paise = row
            if not attempt.remote_link_id:
                raise SystemExit("Selected payment attempt does not have a link ID yet.")
            return attempt.id, attempt.remote_link_id, int(payable_paise)
    finally:
        await engine.dispose()


def _build_payload(
    attempt_id: UUID, link_id: str, amount_paise: int, outcome: str
) -> bytes:
    event_id = f"evt_local_{uuid4().hex[:20]}"
    if outcome == "CAPTURED":
        body = {
            "event_id": event_id,
            "event_type": "CAPTURED",
            "capture": {
                "attempt_id": str(attempt_id),
                "link_id": link_id,
                "payment_id": f"pay_local_{uuid4().hex[:20]}",
                "amount_paise": amount_paise,
                "currency": "INR",
            },
        }
    else:
        body = {
            "event_id": event_id,
            "event_type": outcome,
            "attempt": {"attempt_id": str(attempt_id), "link_id": link_id},
        }
    return json.dumps(body, separators=(",", ":")).encode()


def main() -> None:
    if settings.app_env not in {"local", "test"} or settings.checkout_payment_provider != "local":
        raise SystemExit("local_pay.py requires APP_ENV=local and CHECKOUT_PAYMENT_PROVIDER=local.")
    secret = settings.checkout_payment_webhook_secret
    if secret is None or len(secret.get_secret_value()) < 32:
        raise SystemExit("CHECKOUT_PAYMENT_WEBHOOK_SECRET (32+ chars) must be configured.")

    parser = argparse.ArgumentParser(description="Trigger a signed local payment webhook")
    parser.add_argument("attempt_id", nargs="?", type=UUID, help="PaymentAttempt UUID")
    parser.add_argument(
        "--latest", action="store_true", help="Use latest OPEN local payment attempt"
    )
    parser.add_argument("--outcome", choices=["CAPTURED", "FAILED", "EXPIRED"], default="CAPTURED")
    parser.add_argument("--api-url", default="http://127.0.0.1:8000", help="Backend origin")
    args = parser.parse_args()

    if args.attempt_id is None and not args.latest:
        parser.error("Provide an attempt_id or --latest")

    resolved_id, link_id, amount_paise = asyncio.run(
        _load_attempt(args.attempt_id, latest=args.latest)
    )
    payload = _build_payload(resolved_id, link_id, amount_paise, args.outcome)
    signature = digest(secret.get_secret_value().encode(), payload, "sha256").hex()
    url = f"{args.api_url.rstrip('/')}{settings.api_v1_prefix}/payments/webhooks/local"

    response = httpx.post(
        url,
        content=payload,
        headers={"Content-Type": "application/json", "X-Payment-Signature": signature},
        timeout=5.0,
    )
    print(f"{response.status_code} {response.text}")
    if response.status_code >= 400:
        sys.exit(1)


if __name__ == "__main__":
    main()
