import pytest
from sqlalchemy import text
from sqlalchemy.exc import DBAPIError
from sqlalchemy.ext.asyncio import AsyncConnection


@pytest.mark.parametrize(
    "statement",
    [
        "UPDATE audit_events SET outcome = 'DENIED'",
        "DELETE FROM audit_events",
        "TRUNCATE audit_events",
    ],
)
async def test_audit_records_cannot_be_changed(
    database_connection: AsyncConnection, statement: str
) -> None:
    with pytest.raises(DBAPIError, match="Audit events are append-only"):
        async with database_connection.begin_nested():
            await database_connection.execute(text(statement))
