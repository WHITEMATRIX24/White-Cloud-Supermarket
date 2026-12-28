from collections.abc import AsyncIterator

import pytest
from conftest import historical_schema, migration_config
from httpx import ASGITransport, AsyncClient
from sqlalchemy import inspect
from sqlalchemy.engine import Connection
from sqlalchemy.ext.asyncio import AsyncConnection, AsyncSession

from alembic import command
from app.core.config import settings
from app.db.session import get_db_session
from app.main import app
from app.modules.platform.models import (
    LegalEntity,
    ServiceArea,
    ServiceAreaPostalCode,
    Store,
    StoreServiceArea,
)

SERVICEABILITY_PATH = f"{settings.api_v1_prefix}/serviceability"


@pytest.mark.parametrize(
    "postal_code", [None, "012345", "12345", "1234567", "12345x", "１２３４５６"]
)
async def test_serviceability_rejects_invalid_postal_codes(postal_code: str | None) -> None:
    params = {} if postal_code is None else {"postal_code": postal_code}
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        response = await client.get(SERVICEABILITY_PATH, params=params)

    assert response.status_code == 422


async def test_serviceability_selects_only_active_coverage(
    database_connection: AsyncConnection,
) -> None:
    async with AsyncSession(bind=database_connection) as session:
        first_entity = LegalEntity(code="FIRST", legal_name="First entity")
        other_entity = LegalEntity(code="OTHER", legal_name="Other entity")
        first_area = ServiceArea(code="A", name="First area")
        other_area = ServiceArea(code="B", name="Other area")
        session.add_all([first_entity, other_entity, first_area, other_area])
        await session.flush()

        first_store = Store(legal_entity_id=first_entity.id, code="A", name="First store")
        other_store = Store(legal_entity_id=other_entity.id, code="B", name="Other store")
        session.add_all([first_store, other_store])
        await session.flush()

        first_mapping = StoreServiceArea(
            store_id=first_store.id, service_area_id=first_area.id, priority=10
        )
        other_mapping = StoreServiceArea(
            store_id=first_store.id, service_area_id=other_area.id, priority=10
        )
        preferred_mapping = StoreServiceArea(
            store_id=other_store.id, service_area_id=first_area.id, priority=5
        )
        session.add_all(
            [
                ServiceAreaPostalCode(service_area_id=first_area.id, postal_code="560001"),
                ServiceAreaPostalCode(service_area_id=other_area.id, postal_code="560001"),
                first_mapping,
                other_mapping,
                preferred_mapping,
            ]
        )
        await session.flush()

        async def override_session() -> AsyncIterator[AsyncSession]:
            yield session

        app.dependency_overrides[get_db_session] = override_session
        try:
            async with AsyncClient(
                transport=ASGITransport(app=app), base_url="http://test"
            ) as client:
                preferred = await client.get(SERVICEABILITY_PATH, params={"postal_code": "560001"})
                assert preferred.status_code == 200
                assert preferred.json() == {
                    "serviceable": True,
                    "store_id": str(other_store.id),
                    "service_area_id": str(first_area.id),
                }

                preferred_mapping.priority = 10
                await session.flush()
                tied = await client.get(SERVICEABILITY_PATH, params={"postal_code": "560001"})
                assert tied.json()["store_id"] == str(first_store.id)
                assert tied.json()["service_area_id"] == str(first_area.id)

                first_area.is_active = False
                await session.flush()
                fallback = await client.get(SERVICEABILITY_PATH, params={"postal_code": "560001"})
                assert fallback.json()["service_area_id"] == str(other_area.id)

                for record in (first_store, first_entity, other_mapping):
                    record.is_active = False
                    await session.flush()
                    disabled = await client.get(
                        SERVICEABILITY_PATH, params={"postal_code": "560001"}
                    )
                    assert disabled.json() == {
                        "serviceable": False,
                        "store_id": None,
                        "service_area_id": None,
                    }
                    record.is_active = True

                unknown = await client.get(SERVICEABILITY_PATH, params={"postal_code": "560099"})
                assert unknown.status_code == 200
                assert unknown.json()["serviceable"] is False
        finally:
            app.dependency_overrides.pop(get_db_session)


async def test_platform_migration_matches_models_and_downgrades(
    database_connection: AsyncConnection,
) -> None:
    def check_and_downgrade(connection: Connection) -> None:
        config = migration_config(connection)
        command.check(config)
        with historical_schema(connection, "0001_platform_serviceability") as original:
            command.downgrade(original, "base")
            assert inspect(connection).get_table_names() == ["alembic_version"]
        with historical_schema(connection, "0028_receiver_corrections") as protected:
            with pytest.raises(RuntimeError, match="Correction history must be retained"):
                command.downgrade(protected, "-1")

    await database_connection.run_sync(check_and_downgrade)
