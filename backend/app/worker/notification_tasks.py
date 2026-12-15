from asyncio import run

from sqlalchemy.exc import OperationalError
from sqlalchemy.ext.asyncio import async_sessionmaker, create_async_engine
from sqlalchemy.pool import NullPool

from app.core.config import settings
from app.modules.notifications.providers import sms_provider
from app.modules.notifications.worker import send_notifications
from app.worker.celery_app import celery_app


async def deliver_notifications() -> int:
    provider = sms_provider()
    if provider is None:
        return 0
    engine = create_async_engine(settings.database_url, poolclass=NullPool, hide_parameters=True)
    try:
        sessions = async_sessionmaker(engine, expire_on_commit=False)
        return await send_notifications(sessions, provider)
    finally:
        await engine.dispose()


@celery_app.task(
    name="notifications.deliver",
    autoretry_for=(OperationalError,),
    retry_backoff=True,
    retry_kwargs={"max_retries": 5},
    reject_on_worker_lost=True,
)
def dispatch() -> int:
    return run(deliver_notifications())


async def deliver_push_notifications() -> int:
    from app.modules.notifications.push import deliver_push, push_provider

    provider = push_provider()
    if provider is None:
        return 0
    engine = create_async_engine(settings.database_url, poolclass=NullPool, hide_parameters=True)
    try:
        return await deliver_push(async_sessionmaker(engine, expire_on_commit=False), provider)
    finally:
        await engine.dispose()


@celery_app.task(
    name="notifications.push",
    autoretry_for=(OperationalError,),
    retry_backoff=True,
    retry_kwargs={"max_retries": 5},
    reject_on_worker_lost=True,
)
def dispatch_push() -> int:
    return run(deliver_push_notifications())
