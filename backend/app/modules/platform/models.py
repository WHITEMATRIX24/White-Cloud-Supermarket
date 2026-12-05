from uuid import UUID, uuid4

from sqlalchemy import CheckConstraint, ForeignKey, Index, String, true
from sqlalchemy.orm import Mapped, mapped_column

from app.db.base import Base


class LegalEntity(Base):
    __tablename__ = "legal_entities"

    id: Mapped[UUID] = mapped_column(primary_key=True, default=uuid4)
    code: Mapped[str] = mapped_column(String(32), unique=True)
    legal_name: Mapped[str] = mapped_column(String(200))
    is_active: Mapped[bool] = mapped_column(server_default=true())


class Store(Base):
    __tablename__ = "stores"

    id: Mapped[UUID] = mapped_column(primary_key=True, default=uuid4)
    legal_entity_id: Mapped[UUID] = mapped_column(ForeignKey("legal_entities.id"), index=True)
    code: Mapped[str] = mapped_column(String(32), unique=True)
    name: Mapped[str] = mapped_column(String(200))
    timezone: Mapped[str] = mapped_column(String(64), server_default="Asia/Kolkata")
    is_active: Mapped[bool] = mapped_column(server_default=true())


class ServiceArea(Base):
    __tablename__ = "service_areas"

    id: Mapped[UUID] = mapped_column(primary_key=True, default=uuid4)
    code: Mapped[str] = mapped_column(String(32), unique=True)
    name: Mapped[str] = mapped_column(String(200))
    is_active: Mapped[bool] = mapped_column(server_default=true())


class ServiceAreaPostalCode(Base):
    __tablename__ = "service_area_postal_codes"
    __table_args__ = (
        CheckConstraint("postal_code ~ '^[1-9][0-9]{5}$'", name="ck_service_area_postal_code"),
        Index("ix_service_area_postal_codes_lookup", "postal_code", "service_area_id"),
    )

    service_area_id: Mapped[UUID] = mapped_column(ForeignKey("service_areas.id"), primary_key=True)
    postal_code: Mapped[str] = mapped_column(String(6), primary_key=True)


class StoreServiceArea(Base):
    __tablename__ = "store_service_areas"
    __table_args__ = (CheckConstraint("priority >= 0", name="ck_store_service_area_priority"),)

    store_id: Mapped[UUID] = mapped_column(ForeignKey("stores.id"), primary_key=True)
    service_area_id: Mapped[UUID] = mapped_column(
        ForeignKey("service_areas.id"), primary_key=True, index=True
    )
    priority: Mapped[int] = mapped_column(server_default="0")
    is_active: Mapped[bool] = mapped_column(server_default=true())
