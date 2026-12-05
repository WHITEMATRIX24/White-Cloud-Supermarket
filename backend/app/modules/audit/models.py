from datetime import datetime
from uuid import UUID, uuid4

from sqlalchemy import CheckConstraint, DateTime, ForeignKey, Index, String, func, text
from sqlalchemy.dialects.postgresql import JSONB
from sqlalchemy.orm import Mapped, mapped_column

from app.db.base import Base


class AuditEvent(Base):
    __tablename__ = "audit_events"
    __table_args__ = (
        CheckConstraint("outcome IN ('SUCCESS', 'DENIED')", name="ck_audit_events_outcome"),
        Index("ix_audit_events_target", "target_type", "target_id", "occurred_at"),
    )

    id: Mapped[UUID] = mapped_column(primary_key=True, default=uuid4)
    occurred_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True), server_default=func.now()
    )
    action: Mapped[str] = mapped_column(String(64))
    outcome: Mapped[str] = mapped_column(String(8))
    target_type: Mapped[str] = mapped_column(String(32))
    target_id: Mapped[UUID]
    actor_user_id: Mapped[UUID | None] = mapped_column(ForeignKey("users.id"))
    store_id: Mapped[UUID | None] = mapped_column(ForeignKey("stores.id"))
    request_id: Mapped[UUID] = mapped_column(index=True)
    facts: Mapped[dict[str, str | bool]] = mapped_column(JSONB, server_default=text("'{}'::jsonb"))
