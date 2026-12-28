import logging
from asyncio import run
from uuid import NAMESPACE_URL, uuid5

from sqlalchemy import exists, select, text
from sqlalchemy.ext.asyncio import async_sessionmaker, create_async_engine
from sqlalchemy.pool import NullPool

from app.core.config import settings
from app.core.problems import CommandProblem
from app.modules.delivery import dispatch
from app.modules.delivery.models import DeliveryTask
from app.modules.fulfilment import picking
from app.modules.fulfilment.models import PickTask
from app.modules.identity.availability import available_staff
from app.modules.invoicing import service as invoicing
from app.modules.invoicing.models import Invoice
from app.modules.orders.models import Order
from app.modules.platform.models import Store
from app.modules.platform.stores import lock_operating_store
from app.worker.celery_app import celery_app

logger = logging.getLogger(__name__)


def command_key(kind, target):
    return uuid5(NAMESPACE_URL, f"white-cloud:automation:{kind}:{target}")


async def candidates(db, kind):
    if kind == "invoice":
        query = (
            select(Order.id, Order.store_id)
            .where(
                Order.status == "DELIVERED",
                ~exists(select(Invoice.id).where(Invoice.order_id == Order.id)),
            )
            .order_by(Order.created_at, Order.id)
        )
    else:
        task = PickTask if kind == "picker" else DeliveryTask
        assignee = task.picker_id if kind == "picker" else task.rider_id
        status = "CONFIRMED" if kind == "picker" else "PACKED"
        query = (
            select(task.id, task.store_id)
            .join(Order, Order.id == task.order_id)
            .join(Store, Store.id == task.store_id)
            .where(
                task.state == "QUEUED",
                assignee.is_(None),
                Order.status == status,
                Order.safety_blocked.is_(False),
                Store.is_active.is_(True),
            )
            .order_by(Order.window_start, task.created_at, task.id)
        )
    return list((await db.execute(query)).all())


async def process_one(db, kind, target, store):
    # Serialize automated selections across stores, then use existing store/order locks.
    await db.execute(text("SELECT pg_advisory_xact_lock(573947201)"))
    operating_store = await lock_operating_store(db, store)
    key = command_key(kind, target)
    if kind == "invoice":
        if await db.scalar(select(Invoice.id).where(Invoice.order_id == target)):
            return False
        await invoicing.issue_invoice(db, store, target, None, key)
        return True
    if not operating_store.is_active:
        return False
    role = "PICKER_PACKER" if kind == "picker" else "RIDER"
    users = await available_staff(db, store, role)
    if not users:
        return False
    # Keep existing service eligibility and state checks, and never replace manual assignments.
    if kind == "picker":
        await picking.assign(db, store, target, users[0], None, key, manager=True)
    else:
        await dispatch.assign_rider(
            db, store, target, None, key, dispatch.RiderInput(rider_id=users[0])
        )
    return True


async def automate(session_factory=None):
    engine = None
    if session_factory is None:
        engine = create_async_engine(
            settings.database_url, poolclass=NullPool, hide_parameters=True
        )
        session_factory = async_sessionmaker(engine, expire_on_commit=False)
    counts = {"picker": 0, "rider": 0, "invoice": 0}
    try:
        for kind, enabled in (
            ("picker", settings.auto_picker_assignment),
            ("rider", settings.auto_rider_assignment),
            ("invoice", settings.auto_invoice_issuance and settings.app_env in {"local", "test"}),
        ):
            if not enabled:
                continue
            async with session_factory.begin() as db:
                rows = await candidates(db, kind)
            for target, store in rows:
                try:
                    async with session_factory.begin() as db:
                        changed = await process_one(db, kind, target, store)
                    counts[kind] += int(changed)
                except CommandProblem as error:
                    logger.warning(
                        "Automation deferred: kind=%s target=%s code=%s", kind, target, error.code
                    )
                except Exception:
                    logger.exception(
                        "Automation transaction failed: kind=%s target=%s", kind, target
                    )
        return counts
    finally:
        if engine is not None:
            await engine.dispose()


@celery_app.task(name="operations.automate", reject_on_worker_lost=True)
def dispatch_automation():
    return run(automate())
