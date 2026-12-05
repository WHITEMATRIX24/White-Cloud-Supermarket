from asyncio import run

from sqlalchemy.exc import OperationalError
from sqlalchemy.ext.asyncio import async_sessionmaker, create_async_engine
from sqlalchemy.pool import NullPool

from app.core.config import settings
from app.core.problems import CommandProblem
from app.modules.assisted_orders.maintenance import LocalPaymentLinkSender, deliver_payment_links
from app.modules.payments.providers import configured_provider
from app.modules.payments.reconciliation import reconcile_payments
from app.modules.payments.refunds import process_refunds
from app.worker.celery_app import celery_app


async def maintain_payments() -> dict[str, int]:
    try:
        provider = configured_provider()
    except CommandProblem:
        return {"captures": 0, "refunds": 0}
    engine = create_async_engine(settings.database_url, poolclass=NullPool, hide_parameters=True)
    sessions = async_sessionmaker(engine, expire_on_commit=False)
    try:
        refunded = await process_refunds(sessions, provider)
        reconciled = await reconcile_payments(sessions, provider)
        return {"captures": reconciled, "refunds": refunded}
    finally:
        await engine.dispose()


@celery_app.task(
    name="payments.maintain",
    autoretry_for=(OperationalError,),
    retry_backoff=True,
    retry_kwargs={"max_retries": 5},
    reject_on_worker_lost=True,
)
def maintain() -> dict[str, int]:
    return run(maintain_payments())


async def dispatch_local_payment_links() -> int:
    if not settings.assisted_sms_local_enabled or settings.checkout_payment_provider != "local":
        return 0
    try:
        provider = configured_provider()
    except CommandProblem:
        return 0
    engine = create_async_engine(settings.database_url, poolclass=NullPool, hide_parameters=True)
    try:
        sessions = async_sessionmaker(engine, expire_on_commit=False)
        return await deliver_payment_links(sessions, provider, LocalPaymentLinkSender())
    finally:
        await engine.dispose()


@celery_app.task(
    name="payments.assisted_links",
    autoretry_for=(OperationalError,),
    retry_backoff=True,
    reject_on_worker_lost=True,
)
def assisted_links() -> int:
    return run(dispatch_local_payment_links())
