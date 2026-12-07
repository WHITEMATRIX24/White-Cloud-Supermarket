from sqlalchemy import func, select
from sqlalchemy.ext.asyncio import AsyncSession

from app.modules.orders.admin_metrics import scoped_order_ids
from app.modules.payments.models import PaymentCapture, RefundRequest


async def pending_refund_count(db: AsyncSession, store_order_ids) -> int:
    count = await db.scalar(
        select(func.count())
        .select_from(RefundRequest)
        .join(PaymentCapture, PaymentCapture.id == RefundRequest.capture_id)
        .where(PaymentCapture.order_id.in_(store_order_ids), RefundRequest.state != "SETTLED")
    )
    return count or 0


async def payment_report(db, store, since, until, limit):
    capture = PaymentCapture
    refund = RefundRequest
    grouped = [
        func.coalesce(func.sum(refund.amount_paise).filter(condition), 0)
        for condition in (
            refund.state == "SETTLED",
            refund.state.in_(("REQUESTED", "PROCESSING")),
            refund.state == "REVIEW",
        )
    ]
    rows = await db.execute(
        select(
            capture.order_id,
            capture.provider,
            capture.currency,
            capture.outcome,
            capture.amount_paise,
            *grouped,
            capture.recorded_at,
        )
        .outerjoin(refund, refund.capture_id == capture.id)
        .where(
            capture.order_id.in_(scoped_order_ids(store)),
            capture.recorded_at >= since,
            capture.recorded_at < until,
        )
        .group_by(capture.id)
        .order_by(capture.recorded_at.desc(), capture.id)
        .limit(limit)
    )
    return (
        (
            "Order",
            "Provider",
            "Currency",
            "Capture outcome",
            "Captured (minor units)",
            "Refunded (minor units)",
            "Pending (minor units)",
            "Review (minor units)",
            "Captured at",
        ),
        rows.all(),
    )
