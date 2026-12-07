from datetime import UTC, datetime, timedelta
from hashlib import sha256
from uuid import UUID

from sqlalchemy import func, or_, select

from app.core.problems import CommandProblem
from app.modules.payments.models import PaymentAttempt, PaymentReconciliation
from app.modules.payments.providers import HostedPaymentProvider, ProviderNotice
from app.modules.payments.service import record_notice

CHECK_INTERVAL = timedelta(minutes=2)
LOOKBACK = timedelta(days=2)


async def provider_notices(provider: HostedPaymentProvider, attempt_id: UUID, link_id: str):
    result = []
    for capture in await provider.lookup_captures(attempt_id, link_id):
        # Keep the same observation and idempotency identity across manual and scheduled checks.
        payload = capture.model_dump_json().encode()
        event_key = sha256(f"{attempt_id}:{capture.payment_id}".encode()).hexdigest()
        notice = ProviderNotice(
            event_id=f"reconciled_{event_key}", event_type="CAPTURED", capture=capture
        )
        result.append((notice, sha256(payload).hexdigest()))
    return result


async def reconcile_payments(session_factory, provider: HostedPaymentProvider) -> int:
    now = datetime.now(UTC)
    async with session_factory.begin() as db:
        candidates = list(
            await db.scalars(
                select(PaymentAttempt.id)
                .where(
                    PaymentAttempt.provider == provider.name,
                    PaymentAttempt.remote_link_id.is_not(None),
                    PaymentAttempt.expires_at > now - LOOKBACK,
                    or_(
                        PaymentAttempt.checked_at.is_(None),
                        PaymentAttempt.checked_at <= now - CHECK_INTERVAL,
                    ),
                )
                .order_by(PaymentAttempt.checked_at.asc().nulls_first(), PaymentAttempt.created_at)
                .limit(25)
            )
        )
    processed = 0
    for attempt_id in candidates:
        processed += await _reconcile_attempt(session_factory, provider, attempt_id, now)
    return processed


async def _reconcile_attempt(
    session_factory, provider: HostedPaymentProvider, attempt_id: UUID, now: datetime
) -> int:
    async with session_factory.begin() as db:
        attempt = await db.get(PaymentAttempt, attempt_id, with_for_update={"key_share": True})
        if attempt.checked_at is not None and attempt.checked_at > now - CHECK_INTERVAL:
            return 0
        attempt.checked_at = now
        link_id = attempt.remote_link_id
    accepted = 0
    outcome = "CHECKED"
    try:
        for notice, digest in await provider_notices(provider, attempt_id, link_id):
            async with session_factory.begin() as db:
                await record_notice(db, provider.name, notice, digest)
            accepted += 1
    except CommandProblem as error:
        outcome = error.code
    async with session_factory.begin() as db:
        db.add(
            PaymentReconciliation(
                payment_attempt_id=attempt_id,
                outcome=outcome,
                capture_count=accepted,
                checked_at=func.now(),
            )
        )
    return accepted
