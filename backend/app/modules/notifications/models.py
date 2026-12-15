from datetime import datetime
from uuid import UUID, uuid4

from sqlalchemy import (
    CheckConstraint,
    DateTime,
    ForeignKey,
    Index,
    String,
    UniqueConstraint,
    false,
    func,
)
from sqlalchemy.dialects.postgresql import JSONB
from sqlalchemy.orm import Mapped, mapped_column

from app.db.base import Base


class OutboxEvent(Base):
    __tablename__ = "outbox_events"
    __table_args__ = (
        UniqueConstraint(
            "aggregate_type", "aggregate_id", "version", "event_type", name="uq_outbox_event"
        ),
        CheckConstraint(
            "version > 0 AND attempts >= 0 AND replays >= 0"
            " AND state IN ('PENDING','LEASED','DONE','DEAD')"
            " AND ((state = 'LEASED') = (lease_id IS NOT NULL AND leased_until IS NOT NULL))",
            name="ck_outbox_state",
        ),
        Index("ix_outbox_due", "state", "next_at"),
    )

    id: Mapped[UUID] = mapped_column(primary_key=True, default=uuid4)
    aggregate_type: Mapped[str] = mapped_column(String(24))
    aggregate_id: Mapped[UUID]
    version: Mapped[int]
    event_type: Mapped[str] = mapped_column(String(48))
    store_id: Mapped[UUID] = mapped_column(ForeignKey("stores.id"))
    customer_id: Mapped[UUID] = mapped_column(ForeignKey("customer_profiles.user_id"))
    payload: Mapped[dict] = mapped_column(JSONB)
    created_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), server_default=func.now())
    state: Mapped[str] = mapped_column(String(8), server_default="PENDING")
    attempts: Mapped[int] = mapped_column(server_default="0")
    replays: Mapped[int] = mapped_column(server_default="0")
    next_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), server_default=func.now())
    lease_id: Mapped[UUID | None]
    leased_until: Mapped[datetime | None] = mapped_column(DateTime(timezone=True))
    finished_at: Mapped[datetime | None] = mapped_column(DateTime(timezone=True))
    last_error: Mapped[str | None] = mapped_column(String(64))


class NotificationTemplate(Base):
    __tablename__ = "notification_templates"
    __table_args__ = (
        UniqueConstraint(
            "event_type", "channel", "revision", name="uq_notification_template_revision"
        ),
        CheckConstraint(
            "revision > 0 AND channel IN ('SMS','PUSH','EMAIL')", name="ck_notification_template"
        ),
    )

    id: Mapped[UUID] = mapped_column(primary_key=True, default=uuid4)
    event_type: Mapped[str] = mapped_column(String(48))
    channel: Mapped[str] = mapped_column(String(8))
    revision: Mapped[int]
    template_ref: Mapped[str] = mapped_column(String(96))
    approved_by: Mapped[UUID] = mapped_column(ForeignKey("users.id"))
    approved_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True), server_default=func.now()
    )


class NotificationPreference(Base):
    __tablename__ = "notification_preferences"
    __table_args__ = (
        CheckConstraint(
            "channel IN ('SMS','PUSH','EMAIL')", name="ck_notification_preference_channel"
        ),
    )

    customer_id: Mapped[UUID] = mapped_column(
        ForeignKey("customer_profiles.user_id"), primary_key=True
    )
    channel: Mapped[str] = mapped_column(String(8), primary_key=True)
    optional_enabled: Mapped[bool] = mapped_column(server_default=false())


class NotificationRecord(Base):
    __tablename__ = "notification_records"
    __table_args__ = (
        UniqueConstraint("event_id", "channel", name="uq_notification_event_channel"),
        UniqueConstraint(
            "provider", "provider_reference", name="uq_notification_provider_reference"
        ),
        CheckConstraint(
            "state IN ('PENDING','SUBMITTED','DELIVERED','FAILED','REVIEW')",
            name="ck_notification_state",
        ),
    )

    id: Mapped[UUID] = mapped_column(primary_key=True, default=uuid4)
    event_id: Mapped[UUID] = mapped_column(ForeignKey("outbox_events.id"))
    template_id: Mapped[UUID] = mapped_column(ForeignKey("notification_templates.id"))
    channel: Mapped[str] = mapped_column(String(8))
    provider: Mapped[str] = mapped_column(String(16))
    provider_reference: Mapped[str | None] = mapped_column(String(128))
    state: Mapped[str] = mapped_column(String(12), server_default="PENDING")


class NotificationAttempt(Base):
    __tablename__ = "notification_attempts"
    __table_args__ = (
        UniqueConstraint("notification_id", "number", name="uq_notification_attempt_number"),
        CheckConstraint("number > 0", name="ck_notification_attempt_number"),
    )

    id: Mapped[UUID] = mapped_column(primary_key=True, default=uuid4)
    notification_id: Mapped[UUID] = mapped_column(ForeignKey("notification_records.id"))
    number: Mapped[int]
    outcome: Mapped[str] = mapped_column(String(24))
    error_code: Mapped[str | None] = mapped_column(String(64))
    created_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), server_default=func.now())


class PushDevice(Base):
    __tablename__ = "push_devices"
    __table_args__ = (
        CheckConstraint("app IN ('CUSTOMER','STAFF')", name="ck_push_device_app"),
        Index("ix_push_device_user", "user_id"),
    )

    token_hash: Mapped[str] = mapped_column(String(64), primary_key=True)
    token: Mapped[str] = mapped_column(String(4096))
    user_id: Mapped[UUID] = mapped_column(ForeignKey("users.id"))
    session_id: Mapped[UUID] = mapped_column(ForeignKey("auth_sessions.id"), unique=True)
    app: Mapped[str] = mapped_column(String(8))
    updated_at: Mapped[datetime] = mapped_column(DateTime(timezone=True))


class InboxNotice(Base):
    __tablename__ = "inbox_notices"
    __table_args__ = (
        UniqueConstraint("user_id", "source_key", name="uq_inbox_notice_source"),
        CheckConstraint("app IN ('CUSTOMER','STAFF')", name="ck_inbox_notice_app"),
        Index("ix_inbox_notice_user_time", "user_id", "created_at", "id"),
        Index("ix_inbox_notice_fanout", "fanout_at", "created_at"),
    )

    id: Mapped[UUID] = mapped_column(primary_key=True, default=uuid4)
    user_id: Mapped[UUID] = mapped_column(ForeignKey("users.id"))
    store_id: Mapped[UUID] = mapped_column(ForeignKey("stores.id"))
    app: Mapped[str] = mapped_column(String(8))
    source_key: Mapped[str] = mapped_column(String(180))
    event_type: Mapped[str] = mapped_column(String(48))
    reference: Mapped[str] = mapped_column(String(100))
    resource_id: Mapped[UUID | None]
    created_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), server_default=func.now())
    read_at: Mapped[datetime | None] = mapped_column(DateTime(timezone=True))
    fanout_at: Mapped[datetime | None] = mapped_column(DateTime(timezone=True))


class PushDelivery(Base):
    __tablename__ = "push_deliveries"
    __table_args__ = (
        UniqueConstraint("notice_id", "token_hash", name="uq_push_delivery_target"),
        CheckConstraint(
            "state IN ('PENDING','LEASED','ACCEPTED','FAILED','SKIPPED') AND attempts >= 0"
            " AND ((state = 'LEASED') = (lease_id IS NOT NULL AND leased_until IS NOT NULL))",
            name="ck_push_delivery_state",
        ),
        Index("ix_push_delivery_due", "state", "next_at"),
    )

    id: Mapped[UUID] = mapped_column(primary_key=True, default=uuid4)
    notice_id: Mapped[UUID] = mapped_column(ForeignKey("inbox_notices.id"))
    token_hash: Mapped[str] = mapped_column(String(64))
    session_id: Mapped[UUID] = mapped_column(ForeignKey("auth_sessions.id"))
    state: Mapped[str] = mapped_column(String(8), server_default="PENDING")
    attempts: Mapped[int] = mapped_column(server_default="0")
    next_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), server_default=func.now())
    lease_id: Mapped[UUID | None]
    leased_until: Mapped[datetime | None] = mapped_column(DateTime(timezone=True))
    provider_reference: Mapped[str | None] = mapped_column(String(256))
    last_error: Mapped[str | None] = mapped_column(String(64))
    finished_at: Mapped[datetime | None] = mapped_column(DateTime(timezone=True))
