from uuid import uuid4

from conftest import historical_schema
from sqlalchemy import text
from sqlalchemy.engine import Connection
from sqlalchemy.ext.asyncio import AsyncConnection

from alembic import command


async def test_publication_upgrade_keeps_existing_records(
    database_connection: AsyncConnection,
) -> None:
    def check(connection: Connection) -> None:
        with historical_schema(connection, "0007_customer_otp") as config:
            category_id = uuid4()
            connection.execute(
                text(
                    "INSERT INTO categories (id, code, name) VALUES (:id, 'EXISTING', 'Existing')"
                ),
                {"id": category_id},
            )
            command.upgrade(config, "head")
            assert (
                connection.scalar(
                    text("SELECT code FROM categories WHERE id = :id"), {"id": category_id}
                )
                == "EXISTING"
            )
            command.check(config)

    await database_connection.run_sync(check)
