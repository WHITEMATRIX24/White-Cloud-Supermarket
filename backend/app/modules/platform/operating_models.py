from datetime import date, datetime
from uuid import UUID, uuid4

from sqlalchemy import (
    CheckConstraint,
    DateTime,
    ForeignKey,
    Index,
    String,
    UniqueConstraint,
    func,
    text,
)
from sqlalchemy.dialects.postgresql import ExcludeConstraint
from sqlalchemy.orm import Mapped, mapped_column

from app.db.base import Base


class StoreSchedule(Base):
    __tablename__ = "store_schedules"
    __table_args__ = (
        CheckConstraint(
            "effective_from < effective_to AND revision > 0", name="ck_schedule_bounds"
        ),
        UniqueConstraint("store_id", "revision", name="uq_schedule_revision"),
        ExcludeConstraint(
            ("store_id", "="),
            (text("daterange(effective_from, effective_to, '[)')"), "&&"),
            ops={"store_id": "public.gist_uuid_ops"},
            name="ex_store_schedule_dates",
        ),
    )

    id: Mapped[UUID] = mapped_column(primary_key=True, default=uuid4)
    store_id: Mapped[UUID] = mapped_column(ForeignKey("stores.id"))
    effective_from: Mapped[date]
    effective_to: Mapped[date]
    revision: Mapped[int]
    actor_id: Mapped[UUID] = mapped_column(ForeignKey("users.id"))
    reason: Mapped[str] = mapped_column(String(500))
    created_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), server_default=func.now())


class OperatingHours(Base):
    __tablename__ = "store_operating_hours"
    __table_args__ = (
        CheckConstraint(
            "weekday BETWEEN 0 AND 6 AND opens_minute >= 0 AND opens_minute < closes_minute"
            " AND closes_minute <= 1440",
            name="ck_operating_hours_bounds",
        ),
        ExcludeConstraint(
            ("schedule_id", "="),
            ("weekday", "="),
            (text("int4range(opens_minute, closes_minute, '[)')"), "&&"),
            ops={"schedule_id": "public.gist_uuid_ops", "weekday": "public.gist_int4_ops"},
            name="ex_schedule_weekday_minutes",
        ),
    )

    schedule_id: Mapped[UUID] = mapped_column(ForeignKey("store_schedules.id"), primary_key=True)
    weekday: Mapped[int] = mapped_column(primary_key=True)
    opens_minute: Mapped[int] = mapped_column(primary_key=True)
    closes_minute: Mapped[int]


class StoreClosure(Base):
    __tablename__ = "store_closures"
    __table_args__ = (
        CheckConstraint("starts_at < ends_at", name="ck_store_closure_bounds"),
        CheckConstraint(
            "(revision = 1 AND cancelled_at IS NULL AND cancelled_by IS NULL"
            " AND cancellation_reason IS NULL) OR (revision = 2 AND cancelled_at IS NOT NULL"
            " AND cancelled_by IS NOT NULL AND cancellation_reason IS NOT NULL)",
            name="ck_store_closure_state",
        ),
        Index("ix_store_closure_period", "store_id", "starts_at", "ends_at"),
    )

    id: Mapped[UUID] = mapped_column(primary_key=True, default=uuid4)
    store_id: Mapped[UUID] = mapped_column(ForeignKey("stores.id"))
    starts_at: Mapped[datetime] = mapped_column(DateTime(timezone=True))
    ends_at: Mapped[datetime] = mapped_column(DateTime(timezone=True))
    reason: Mapped[str] = mapped_column(String(500))
    actor_id: Mapped[UUID] = mapped_column(ForeignKey("users.id"))
    revision: Mapped[int] = mapped_column(server_default="1")
    created_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), server_default=func.now())
    cancelled_at: Mapped[datetime | None] = mapped_column(DateTime(timezone=True))
    cancelled_by: Mapped[UUID | None] = mapped_column(ForeignKey("users.id"))
    cancellation_reason: Mapped[str | None] = mapped_column(String(500))
