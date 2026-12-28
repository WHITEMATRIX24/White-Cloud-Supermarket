from uuid import uuid4

from conftest import historical_schema
from sqlalchemy import text
from sqlalchemy.engine import Connection
from sqlalchemy.ext.asyncio import AsyncConnection

from alembic import command


async def test_ingestion_upgrade_preserves_publication_head_data(
    database_connection: AsyncConnection,
) -> None:
    def verify(connection: Connection):
        with historical_schema(connection, "0008_catalogue_publication") as config:
            item = uuid4()
            connection.execute(
                text(
                    "INSERT INTO categories (id, code, name)"
                    " VALUES (:id, 'LEGACY', 'Existing category')"
                ),
                {"id": item},
            )
            connection.execute(
                text(
                    "INSERT INTO category_publication_policies"
                    " (category_id, min_shelf_life_days, expiry_required, declarations)"
                    " VALUES (:id, 3, true, '{}'::jsonb)"
                ),
                {"id": item},
            )
            command.upgrade(config, "head")
            assert (
                connection.scalar(
                    text(
                        "SELECT min_shelf_life_days FROM category_publication_policies "
                        "WHERE category_id = :id"
                    ),
                    {"id": item},
                )
                == 3
            )
            command.check(config)

    await database_connection.run_sync(verify)
