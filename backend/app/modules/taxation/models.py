from datetime import datetime
from uuid import UUID, uuid4

from sqlalchemy import CheckConstraint, DateTime, ForeignKey, String, UniqueConstraint, func, text
from sqlalchemy.dialects.postgresql import ExcludeConstraint
from sqlalchemy.orm import Mapped, mapped_column

from app.db.base import Base


class TaxClassification(Base):
    __tablename__ = "tax_classifications"

    id: Mapped[UUID] = mapped_column(primary_key=True, default=uuid4)
    code: Mapped[str] = mapped_column(String(32), unique=True)
    description: Mapped[str] = mapped_column(String(200))


class DeliveryTaxProfile(Base):
    __tablename__ = "delivery_tax_profiles"
    __table_args__ = (
        UniqueConstraint("classification_id", "revision", name="uq_delivery_tax_profile_revision"),
        CheckConstraint(
            "starts_at < ends_at AND rate_basis_points BETWEEN 0 AND 10000 AND revision > 0",
            name="ck_delivery_tax_profile_bounds",
        ),
        ExcludeConstraint(
            ("classification_id", "="),
            (text("tstzrange(starts_at, ends_at, '[)')"), "&&"),
            ops={"classification_id": "public.gist_uuid_ops"},
            name="ex_delivery_tax_profile_period",
        ),
    )

    id: Mapped[UUID] = mapped_column(primary_key=True, default=uuid4)
    classification_id: Mapped[UUID] = mapped_column(ForeignKey("tax_classifications.id"))
    starts_at: Mapped[datetime] = mapped_column(DateTime(timezone=True))
    ends_at: Mapped[datetime] = mapped_column(DateTime(timezone=True))
    rate_basis_points: Mapped[int]
    tax_inclusive: Mapped[bool]
    revision: Mapped[int]
    actor_id: Mapped[UUID] = mapped_column(ForeignKey("users.id"))
    reason: Mapped[str] = mapped_column(String(500))
    created_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), server_default=func.now())
