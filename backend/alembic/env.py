import asyncio
from logging.config import fileConfig

from sqlalchemy import pool
from sqlalchemy.engine import Connection
from sqlalchemy.ext.asyncio import create_async_engine

from alembic import context
from app.core.config import settings
from app.db.base import Base
from app.modules.assisted_orders import models as assisted_order_models  # noqa: F401
from app.modules.audit import models as audit_models  # noqa: F401
from app.modules.authenticity import models as authenticity_models  # noqa: F401
from app.modules.catalogue import (
    category_models,  # noqa: F401
    media_models,  # noqa: F401
    publication_models,  # noqa: F401
    supplier_models,  # noqa: F401
)
from app.modules.catalogue import models as catalogue_models  # noqa: F401
from app.modules.customer_support import models as support_models  # noqa: F401
from app.modules.delivery import models as delivery_models  # noqa: F401
from app.modules.delivery import proof_models as delivery_proof_models  # noqa: F401
from app.modules.delivery import returns_models as delivery_returns_models  # noqa: F401
from app.modules.delivery_capacity import models as delivery_capacity_models  # noqa: F401
from app.modules.delivery_pricing import models as delivery_pricing_models  # noqa: F401
from app.modules.fulfilment import models as fulfilment_models  # noqa: F401
from app.modules.identity import (
    address_models,  # noqa: F401
    customer_models,  # noqa: F401
    staff_models,  # noqa: F401
)
from app.modules.identity import models as identity_models  # noqa: F401
from app.modules.ingestion import evidence_models  # noqa: F401
from app.modules.ingestion import models as ingestion_models  # noqa: F401
from app.modules.inventory import (
    integrity_models,  # noqa: F401
    reservation_models,  # noqa: F401
)
from app.modules.inventory import models as inventory_models  # noqa: F401
from app.modules.invoicing import models as invoice_models  # noqa: F401
from app.modules.notifications import models as notification_models  # noqa: F401
from app.modules.orders import models as orders_models  # noqa: F401
from app.modules.payments import models as payments_models  # noqa: F401
from app.modules.platform import models as platform_models  # noqa: F401
from app.modules.platform import operating_models  # noqa: F401
from app.modules.taxation import commerce_models  # noqa: F401
from app.modules.taxation import models as taxation_models  # noqa: F401

config = context.config
if config.config_file_name is not None:
    fileConfig(config.config_file_name)

target_metadata = Base.metadata


def run_migrations_offline() -> None:
    context.configure(
        url=settings.database_url,
        target_metadata=target_metadata,
        literal_binds=True,
        dialect_opts={"paramstyle": "named"},
        compare_type=True,
    )
    with context.begin_transaction():
        context.run_migrations()


def do_run_migrations(connection: Connection) -> None:
    context.configure(connection=connection, target_metadata=target_metadata, compare_type=True)
    with context.begin_transaction():
        context.run_migrations()


async def run_migrations_online() -> None:
    connectable = create_async_engine(settings.database_url, poolclass=pool.NullPool)
    try:
        async with connectable.connect() as connection:
            await connection.run_sync(do_run_migrations)
    finally:
        await connectable.dispose()


if context.is_offline_mode():
    run_migrations_offline()
elif (connection := config.attributes.get("connection")) is not None:
    do_run_migrations(connection)
else:
    asyncio.run(run_migrations_online())
