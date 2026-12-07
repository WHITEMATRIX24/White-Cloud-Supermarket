from sqlalchemy import func, select
from sqlalchemy.ext.asyncio import AsyncSession

from app.modules.payments.models import PaymentCapture, RefundRequest


async def pending_refund_count(db: AsyncSession, store_order_ids) -> int:
    count = await db.scalar(
        select(func.count())
        .select_from(RefundRequest)
        .join(PaymentCapture, PaymentCapture.id == RefundRequest.capture_id)
        .where(PaymentCapture.order_id.in_(store_order_ids), RefundRequest.state != "SETTLED")
    )
    return count or 0
