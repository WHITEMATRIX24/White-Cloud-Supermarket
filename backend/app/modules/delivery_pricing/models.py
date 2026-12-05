from datetime import datetime
from uuid import UUID, uuid4

from sqlalchemy import (
    BigInteger,
    CheckConstraint,
    DateTime,
    ForeignKey,
    ForeignKeyConstraint,
    String,
    UniqueConstraint,
    func,
    text,
)
from sqlalchemy.dialects.postgresql import ExcludeConstraint
from sqlalchemy.orm import Mapped, mapped_column

from app.db.base import Base


class DeliveryFeeRule(Base):
    __tablename__ = "delivery_fee_rules"
    __table_args__ = (
        ForeignKeyConstraint(
            ["store_id", "service_area_id"],
            ["store_service_areas.store_id", "store_service_areas.service_area_id"],
        ),
        UniqueConstraint(
            "store_id", "service_area_id", "revision", name="uq_delivery_fee_revision"
        ),
        CheckConstraint(
            "fee_paise >= 0 AND currency = 'INR' AND revision > 0", name="ck_delivery_fee_amount"
        ),
        CheckConstraint(
            "starts_at < ends_at AND status IN ('ACTIVE','DISABLED')", name="ck_delivery_fee_period"
        ),
        ExcludeConstraint(
            ("store_id", "="),
            ("service_area_id", "="),
            (text("tstzrange(starts_at, ends_at, '[)')"), "&&"),
            ops={"store_id": "public.gist_uuid_ops", "service_area_id": "public.gist_uuid_ops"},
            name="ex_delivery_fee_period",
        ),
    )

    id: Mapped[UUID] = mapped_column(primary_key=True, default=uuid4)
    store_id: Mapped[UUID]
    service_area_id: Mapped[UUID]
    fee_paise: Mapped[int] = mapped_column(BigInteger)
    currency: Mapped[str] = mapped_column(String(3), server_default="INR")
    tax_profile_id: Mapped[UUID] = mapped_column(ForeignKey("delivery_tax_profiles.id"))
    starts_at: Mapped[datetime] = mapped_column(DateTime(timezone=True))
    ends_at: Mapped[datetime] = mapped_column(DateTime(timezone=True))
    status: Mapped[str] = mapped_column(String(8), server_default="ACTIVE")
    revision: Mapped[int]
    actor_id: Mapped[UUID] = mapped_column(ForeignKey("users.id"))
    reason: Mapped[str] = mapped_column(String(500))
    created_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), server_default=func.now())
