from uuid import UUID

from sqlalchemy.ext.asyncio import AsyncSession

from app.modules.notifications.models import OutboxEvent

ORDER_EVENTS = {
    "CONFIRMED": "ORDER_CONFIRMED",
    "OUT_FOR_DELIVERY": "ORDER_DISPATCHED",
    "DELIVERY_FAILED": "DELIVERY_FAILED",
    "CANCELLED": "ORDER_CANCELLED",
}


def enqueue(
    db: AsyncSession,
    *,
    aggregate_type: str,
    aggregate_id: UUID,
    version: int,
    event_type: str,
    customer: UUID,
    store: UUID,
    public_ref: str,
) -> None:
    db.add(
        OutboxEvent(
            aggregate_type=aggregate_type,
            aggregate_id=aggregate_id,
            version=version,
            event_type=event_type,
            customer_id=customer,
            store_id=store,
            payload={"public_ref": public_ref},
        )
    )
