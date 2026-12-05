from typing import Literal
from uuid import UUID, uuid4

from sqlalchemy.ext.asyncio import AsyncSession

from app.modules.audit.models import AuditEvent


def record_event(
    session: AsyncSession,
    *,
    action: str,
    outcome: Literal["SUCCESS", "DENIED"],
    target_type: str,
    target_id: UUID,
    actor_user_id: UUID | None = None,
    store_id: UUID | None = None,
    request_id: UUID | None = None,
    facts: dict[str, str | bool] | None = None,
) -> None:
    """Append safe, selected facts within the caller's transaction."""
    session.add(
        AuditEvent(
            action=action,
            outcome=outcome,
            target_type=target_type,
            target_id=target_id,
            actor_user_id=actor_user_id,
            store_id=store_id,
            request_id=request_id or uuid4(),
            facts=facts or {},
        )
    )
