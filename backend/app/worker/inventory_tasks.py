from asyncio import run
from datetime import UTC, datetime
from uuid import UUID, uuid5

from sqlalchemy.exc import OperationalError
from sqlalchemy.ext.asyncio import async_sessionmaker, create_async_engine
from sqlalchemy.pool import NullPool

from app.core.config import settings
from app.core.problems import CommandProblem
from app.modules.inventory.exceptions import report_issue
from app.modules.inventory.expiry import expiry_candidates, process_expiry
from app.modules.inventory.reconciliation import reconcile
from app.modules.platform.stores import active_store_ids, active_store_timezone
from app.worker.celery_app import celery_app


async def _expire_store(sessions, store_id: UUID, timezone: str, key: UUID, at: datetime) -> int:
    async with sessions.begin() as db:
        try:
            candidates = await expiry_candidates(db, store_id, at, timezone)
        except CommandProblem as error:
            if error.code != "INVALID_STORE_TIMEZONE":
                raise
            await report_issue(
                db, store_id, error.code, key, {"timezone": timezone}, scope="expiry"
            )
            return 0
    changed = 0
    for lot_id in candidates:
        async with sessions.begin() as db:
            changed += await process_expiry(db, store_id, lot_id, at, timezone, key)
    return changed


async def run_maintenance(
    job: str, key: UUID, *, at: datetime | None = None, session_factory=None
) -> int:
    engine = None
    if session_factory is None:
        engine = create_async_engine(settings.database_url, poolclass=NullPool)
        session_factory = async_sessionmaker(engine, expire_on_commit=False)
    at = at or datetime.now(UTC)
    total = 0
    try:
        async with session_factory.begin() as db:
            stores = await active_store_ids(db)
        for store_id in stores:
            store_key = uuid5(key, str(store_id))
            async with session_factory.begin() as db:
                timezone = await active_store_timezone(db, store_id)
                if not timezone:
                    continue
                if job == "reconcile":
                    report = await reconcile(db, store_id, at, timezone, store_key)
                    total += report.issue_count
            if job == "expiry":
                total += await _expire_store(session_factory, store_id, timezone, store_key, at)
    finally:
        if engine is not None:
            await engine.dispose()
    return total


@celery_app.task(
    bind=True,
    name="inventory.expire",
    autoretry_for=(OperationalError,),
    retry_backoff=True,
    retry_kwargs={"max_retries": 5},
    reject_on_worker_lost=True,
)
def expiry_task(self) -> int:
    return run(run_maintenance("expiry", UUID(self.request.id)))


@celery_app.task(
    bind=True,
    name="inventory.reconcile",
    autoretry_for=(OperationalError,),
    retry_backoff=True,
    retry_kwargs={"max_retries": 5},
    reject_on_worker_lost=True,
)
def reconciliation_task(self) -> int:
    return run(run_maintenance("reconcile", UUID(self.request.id)))
