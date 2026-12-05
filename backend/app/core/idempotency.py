from collections.abc import Awaitable, Callable
from uuid import UUID

from pydantic import BaseModel
from sqlalchemy.ext.asyncio import AsyncSession

from app.modules.catalogue.commands import claim


async def commit_command[T: BaseModel](
    db: AsyncSession,
    actor_id: UUID,
    key: UUID,
    operation: str,
    body: BaseModel,
    result_type: type[T],
    execute: Callable[[], Awaitable[T]],
) -> T:
    command = await claim(db, actor_id, key, operation, body.model_dump(mode="json"))
    if command.result is not None:
        return result_type.model_validate(command.result)
    result = await execute()
    command.result = result.model_dump(mode="json")
    await db.commit()
    return result
