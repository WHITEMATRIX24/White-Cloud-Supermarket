from uuid import UUID

from sqlalchemy.ext.asyncio import AsyncSession

from app.modules.notifications.models import InboxNotice, OutboxEvent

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
    support_update: str | None = None,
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

    if event_type in CUSTOMER_PUSH_EVENTS:
        db.add(
            InboxNotice(
                user_id=customer,
                store_id=store,
                app="CUSTOMER",
                source_key=f"{aggregate_type}:{aggregate_id}:{version}:{event_type}",
                event_type=(
                    support_update
                    if event_type == "SUPPORT_CASE_UPDATED" and support_update
                    else event_type
                ),
                reference=public_ref[:100],
                resource_id=aggregate_id if aggregate_type in {"order", "support_case"} else None,
            )
        )


CUSTOMER_PUSH_EVENTS = frozenset(
    {
        "DELIVERY_RESCHEDULED",
        "ORDER_CONFIRMED",
        "ORDER_DISPATCHED",
        "DELIVERY_FAILED",
        "ORDER_CANCELLED",
        "ORDER_DELIVERED",
        "PAYMENT_PAID",
        "REFUND_INITIATED",
        "REFUND_SETTLED",
        "INVOICE_AVAILABLE",
        "SUPPORT_CASE_UPDATED",
    }
)


def staff_notice(
    db: AsyncSession, *, user: UUID, store: UUID, event_type: str, task: UUID, request: UUID
) -> None:
    db.add(
        InboxNotice(
            user_id=user,
            store_id=store,
            app="STAFF",
            source_key=f"{event_type}:{task}:{request}",
            event_type=event_type,
            reference="",
            resource_id=task,
        )
    )


def delivered_notice(
    db: AsyncSession, *, user: UUID, store: UUID, order: UUID, version: int, reference: str
) -> None:
    db.add(
        InboxNotice(
            user_id=user,
            store_id=store,
            app="CUSTOMER",
            source_key=f"order:{order}:{version}:ORDER_DELIVERED",
            event_type="ORDER_DELIVERED",
            reference=reference[:100],
            resource_id=order,
        )
    )
