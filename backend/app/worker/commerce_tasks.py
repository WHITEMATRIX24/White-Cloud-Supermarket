from asyncio import run
from datetime import UTC, datetime
from uuid import UUID, uuid5

from sqlalchemy.exc import OperationalError
from sqlalchemy.ext.asyncio import async_sessionmaker, create_async_engine
from sqlalchemy.pool import NullPool

from app.core.config import settings
from app.modules.assisted_orders.maintenance import maintain_assisted_due
from app.modules.fulfilment.safety import maintain_fulfilment_safety
from app.modules.orders.lifecycle import maintain_order, orders_for_maintenance
from app.worker.celery_app import celery_app


async def sweep_orders(
    key: UUID,
    *,
    at: datetime | None = None,
    session_factory=None,
) -> int:
    engine = None
    if session_factory is None:
        engine = create_async_engine(
            settings.database_url, poolclass=NullPool, hide_parameters=True
        )
        session_factory = async_sessionmaker(engine, expire_on_commit=False)
    try:
        async with session_factory.begin() as db:
            rows = await orders_for_maintenance(db)
        changes = 0
        for order_id, store_id in rows:
            async with session_factory.begin() as db:
                changes += await maintain_order(
                    db, order_id, store_id, at or datetime.now(UTC), uuid5(key, str(order_id))
                )
        await maintain_assisted_due(session_factory, at or datetime.now(UTC), key)
        await maintain_fulfilment_safety(session_factory, at or datetime.now(UTC), key)
        return changes
    finally:
        if engine is not None:
            await engine.dispose()


@celery_app.task(
    bind=True,
    name="commerce.sweep",
    autoretry_for=(OperationalError,),
    retry_backoff=True,
    retry_kwargs={"max_retries": 5},
    reject_on_worker_lost=True,
)
def sweep(self) -> int:
    return run(sweep_orders(UUID(self.request.id)))
