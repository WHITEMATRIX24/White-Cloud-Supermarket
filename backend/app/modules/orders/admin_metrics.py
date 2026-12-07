from datetime import datetime
from uuid import UUID

from sqlalchemy import func, select
from sqlalchemy.ext.asyncio import AsyncSession

from app.modules.orders.models import Order, OrderException


def scoped_order_ids(store: UUID):
    return select(Order.id).where(Order.store_id == store)


async def order_metrics(db: AsyncSession, store: UUID, since: datetime) -> tuple[int, int]:
    orders = await db.scalar(
        select(func.count())
        .select_from(Order)
        .where(
            Order.store_id == store,
            Order.created_at >= since,
        )
    )
    payment_issues = await db.scalar(
        select(func.count())
        .select_from(OrderException)
        .where(
            OrderException.store_id == store,
            OrderException.created_at >= since,
            OrderException.code.in_(
                (
                    "PAYMENT_COLLECTED_PROOF_FAILED",
                    "PAID_DELIVERY_FAILED",
                    "PAY_AT_DOOR_COLLECTION_OVERDUE",
                    "LATE_PAYMENT",
                )
            ),
        )
    )
    return orders or 0, payment_issues or 0
