import json
from hashlib import sha256
from uuid import UUID

from sqlalchemy.dialects.postgresql import insert
from sqlalchemy.ext.asyncio import AsyncSession

from app.core.problems import CommandProblem
from app.modules.catalogue.publication_models import PublicationCommand
from app.modules.identity.authorization import ActorContext, PermissionCode, has_permission
from app.modules.platform.stores import is_active_store


async def authorize(
    db: AsyncSession, actor: ActorContext, store_id: UUID, permission: PermissionCode
) -> None:
    if not await has_permission(db, actor, permission, store_id=store_id):
        raise CommandProblem(403, "STORE_SCOPE_DENIED")
    if not await is_active_store(db, store_id):
        raise CommandProblem(404, "STORE_NOT_FOUND")


async def claim(
    db: AsyncSession, actor_id: UUID, request_id: UUID, operation: str, payload: dict[str, object]
) -> PublicationCommand:
    fingerprint = sha256(json.dumps((operation, payload), sort_keys=True).encode()).hexdigest()
    await db.execute(
        insert(PublicationCommand)
        .values(
            actor_user_id=actor_id,
            request_id=request_id,
            fingerprint=fingerprint,
        )
        .on_conflict_do_nothing()
    )
    command = await db.get(PublicationCommand, (actor_id, request_id))
    if command is None or command.fingerprint != fingerprint:
        raise CommandProblem(409, "IDEMPOTENCY_CONFLICT")
    return command
