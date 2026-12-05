from datetime import datetime
from decimal import Decimal
from uuid import UUID, uuid4

from sqlalchemy import (
    CheckConstraint,
    DateTime,
    ForeignKey,
    ForeignKeyConstraint,
    Index,
    Numeric,
    String,
    UniqueConstraint,
    func,
    text,
    true,
)
from sqlalchemy.dialects.postgresql import JSONB
from sqlalchemy.orm import Mapped, mapped_column

from app.db.base import Base


class Category(Base):
    __tablename__ = "categories"

    id: Mapped[UUID] = mapped_column(primary_key=True, default=uuid4)
    code: Mapped[str] = mapped_column(String(32), unique=True)
    name: Mapped[str] = mapped_column(String(120))
    parent_id: Mapped[UUID | None] = mapped_column(ForeignKey("categories.id"), index=True)
    is_active: Mapped[bool] = mapped_column(server_default=true())


class Supplier(Base):
    __tablename__ = "suppliers"

    id: Mapped[UUID] = mapped_column(primary_key=True, default=uuid4)
    code: Mapped[str] = mapped_column(String(32), unique=True)
    name: Mapped[str] = mapped_column(String(200))
    is_active: Mapped[bool] = mapped_column(server_default=true())


class Product(Base):
    __tablename__ = "products"

    id: Mapped[UUID] = mapped_column(primary_key=True, default=uuid4)
    created_by: Mapped[UUID] = mapped_column(ForeignKey("users.id"))
    created_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), server_default=func.now())
    is_active: Mapped[bool] = mapped_column(server_default=true())


class Sku(Base):
    __tablename__ = "skus"

    id: Mapped[UUID] = mapped_column(primary_key=True, default=uuid4)
    product_id: Mapped[UUID] = mapped_column(ForeignKey("products.id"), index=True)
    sku_code: Mapped[str] = mapped_column(String(64), unique=True)
    is_active: Mapped[bool] = mapped_column(server_default=true())


class SkuBarcode(Base):
    __tablename__ = "sku_barcodes"
    __table_args__ = (
        CheckConstraint(
            "(scheme = 'GTIN' AND normalized_code ~ '^[0-9]{14}$')"
            " OR (scheme = 'INTERNAL' AND btrim(normalized_code) <> '')",
            name="ck_sku_barcodes_normalized_code",
        ),
        Index(
            "uq_sku_barcodes_active_code",
            "scheme",
            "normalized_code",
            unique=True,
            postgresql_where=text("retired_at IS NULL"),
        ),
    )

    id: Mapped[UUID] = mapped_column(primary_key=True, default=uuid4)
    sku_id: Mapped[UUID] = mapped_column(ForeignKey("skus.id"), index=True)
    scheme: Mapped[str] = mapped_column(String(16))
    normalized_code: Mapped[str] = mapped_column(String(64))
    created_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), server_default=func.now())
    retired_at: Mapped[datetime | None] = mapped_column(DateTime(timezone=True))


class ProductLabelVersion(Base):
    __tablename__ = "product_label_versions"
    __table_args__ = (
        UniqueConstraint("sku_id", "version", name="uq_product_label_versions_number"),
        UniqueConstraint("id", "sku_id", name="uq_product_label_versions_sku"),
        CheckConstraint("version > 0", name="ck_product_label_versions_number"),
        CheckConstraint("jsonb_typeof(declarations) = 'object'", name="ck_product_label_values"),
    )

    id: Mapped[UUID] = mapped_column(primary_key=True, default=uuid4)
    sku_id: Mapped[UUID] = mapped_column(ForeignKey("skus.id"))
    version: Mapped[int]
    is_packaged_food: Mapped[bool]
    declarations: Mapped[dict[str, object]] = mapped_column(
        JSONB, server_default=text("'{}'::jsonb")
    )
    created_by: Mapped[UUID] = mapped_column(ForeignKey("users.id"))
    created_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), server_default=func.now())


class ProductVersion(Base):
    __tablename__ = "product_versions"
    __table_args__ = (
        UniqueConstraint("sku_id", "version", name="uq_product_versions_number"),
        UniqueConstraint("id", "sku_id", name="uq_product_versions_sku"),
        ForeignKeyConstraint(
            ["label_version_id", "sku_id"],
            ["product_label_versions.id", "product_label_versions.sku_id"],
        ),
        CheckConstraint("version > 0", name="ck_product_versions_number"),
        CheckConstraint("mrp_paise >= 0", name="ck_product_versions_mrp"),
        CheckConstraint(
            "(net_quantity IS NULL) = (quantity_unit IS NULL) AND net_quantity > 0",
            name="ck_product_versions_quantity",
        ),
    )

    id: Mapped[UUID] = mapped_column(primary_key=True, default=uuid4)
    sku_id: Mapped[UUID] = mapped_column(ForeignKey("skus.id"))
    label_version_id: Mapped[UUID]
    version: Mapped[int]
    name: Mapped[str] = mapped_column(String(200))
    brand: Mapped[str | None] = mapped_column(String(120))
    variant: Mapped[str | None] = mapped_column(String(120))
    category_id: Mapped[UUID | None] = mapped_column(ForeignKey("categories.id"), index=True)
    tax_classification_id: Mapped[UUID | None] = mapped_column(ForeignKey("tax_classifications.id"))
    net_quantity: Mapped[Decimal | None] = mapped_column(Numeric(12, 4))
    quantity_unit: Mapped[str | None] = mapped_column(String(16))
    mrp_paise: Mapped[int | None]
    created_by: Mapped[UUID] = mapped_column(ForeignKey("users.id"))
    created_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), server_default=func.now())
