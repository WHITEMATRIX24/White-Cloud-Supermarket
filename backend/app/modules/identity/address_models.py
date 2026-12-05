from datetime import datetime
from decimal import Decimal
from uuid import UUID, uuid4

from sqlalchemy import (
    CheckConstraint,
    DateTime,
    ForeignKey,
    Index,
    Numeric,
    String,
    UniqueConstraint,
    false,
    func,
    text,
)
from sqlalchemy.orm import Mapped, mapped_column

from app.db.base import Base


class CustomerAddress(Base):
    __tablename__ = "customer_addresses"
    __table_args__ = (
        UniqueConstraint("id", "customer_id", name="uq_customer_address_owner"),
        CheckConstraint("postal_code ~ '^[1-9][0-9]{5}$'", name="ck_address_postal_code"),
        CheckConstraint("contact_phone ~ '^[+][1-9][0-9]{7,14}$'", name="ck_address_phone"),
        CheckConstraint("country_code = 'IN'", name="ck_address_country"),
        CheckConstraint(
            "(latitude IS NULL AND longitude IS NULL) OR"
            " (latitude IS NOT NULL AND longitude IS NOT NULL"
            " AND latitude BETWEEN -90 AND 90 AND longitude BETWEEN -180 AND 180)",
            name="ck_address_coordinates",
        ),
        CheckConstraint(
            "revision > 0 AND (archived_at IS NULL OR NOT is_default)",
            name="ck_address_revision_state",
        ),
        Index("ix_customer_addresses_owner", "customer_id", "id"),
        Index(
            "uq_customer_address_active_default",
            "customer_id",
            unique=True,
            postgresql_where=text("is_default AND archived_at IS NULL"),
        ),
    )

    id: Mapped[UUID] = mapped_column(primary_key=True, default=uuid4)
    customer_id: Mapped[UUID] = mapped_column(ForeignKey("customer_profiles.user_id"))
    label: Mapped[str] = mapped_column(String(40))
    recipient_name: Mapped[str] = mapped_column(String(120))
    contact_phone: Mapped[str] = mapped_column(String(16))
    building: Mapped[str] = mapped_column(String(160))
    street: Mapped[str] = mapped_column(String(160))
    locality: Mapped[str] = mapped_column(String(120))
    landmark: Mapped[str | None] = mapped_column(String(160))
    city: Mapped[str] = mapped_column(String(100))
    state: Mapped[str] = mapped_column(String(100))
    postal_code: Mapped[str] = mapped_column(String(6))
    country_code: Mapped[str] = mapped_column(String(2), server_default="IN")
    latitude: Mapped[Decimal | None] = mapped_column(Numeric(9, 6))
    longitude: Mapped[Decimal | None] = mapped_column(Numeric(9, 6))
    delivery_instructions: Mapped[str | None] = mapped_column(String(500))
    is_default: Mapped[bool] = mapped_column(server_default=false())
    revision: Mapped[int] = mapped_column(server_default="1")
    created_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), server_default=func.now())
    updated_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), server_default=func.now())
    archived_at: Mapped[datetime | None] = mapped_column(DateTime(timezone=True))
