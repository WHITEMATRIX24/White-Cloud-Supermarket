from datetime import datetime
from uuid import UUID, uuid4

from sqlalchemy import (
    CheckConstraint,
    DateTime,
    ForeignKey,
    ForeignKeyConstraint,
    Index,
    String,
    UniqueConstraint,
    func,
    text,
)
from sqlalchemy.dialects.postgresql import JSONB
from sqlalchemy.orm import Mapped, mapped_column

from app.db.base import Base


class CategoryPublicationPolicy(Base):
    __tablename__ = "category_publication_policies"
    __table_args__ = (
        CheckConstraint("min_shelf_life_days >= 0", name="ck_category_min_shelf_life"),
        CheckConstraint("revision > 0", name="ck_category_policy_revision"),
        CheckConstraint(
            "jsonb_typeof(declarations) = 'object'", name="ck_category_declaration_policy"
        ),
    )

    category_id: Mapped[UUID] = mapped_column(ForeignKey("categories.id"), primary_key=True)
    min_shelf_life_days: Mapped[int]
    expiry_required: Mapped[bool]
    declarations: Mapped[dict[str, list[str]]] = mapped_column(JSONB)
    revision: Mapped[int] = mapped_column(server_default="1")


class ProductVersionOrigin(Base):
    __tablename__ = "product_version_origins"
    __table_args__ = (
        ForeignKeyConstraint(
            ["product_version_id", "sku_id"], ["product_versions.id", "product_versions.sku_id"]
        ),
        ForeignKeyConstraint(
            ["predecessor_id", "sku_id"], ["product_versions.id", "product_versions.sku_id"]
        ),
        CheckConstraint(
            "product_version_id <> predecessor_id", name="ck_product_origin_predecessor"
        ),
    )

    product_version_id: Mapped[UUID] = mapped_column(primary_key=True)
    sku_id: Mapped[UUID]
    store_id: Mapped[UUID] = mapped_column(ForeignKey("stores.id"), index=True)
    predecessor_id: Mapped[UUID | None]


class ProductVersionContributor(Base):
    __tablename__ = "product_version_contributors"

    product_version_id: Mapped[UUID] = mapped_column(
        ForeignKey("product_versions.id"), primary_key=True
    )
    user_id: Mapped[UUID] = mapped_column(ForeignKey("users.id"), primary_key=True)


class ProductDataDecision(Base):
    __tablename__ = "product_data_decisions"
    __table_args__ = (
        CheckConstraint(
            "outcome IN ('APPROVED', 'REJECTED', 'CORRECTION_REQUESTED')",
            name="ck_product_data_outcome",
        ),
        CheckConstraint("id <> previous_id", name="ck_product_data_no_self_reference"),
        UniqueConstraint(
            "id", "product_version_id", "store_id", name="uq_product_data_decision_scope"
        ),
        UniqueConstraint("previous_id", name="uq_product_data_successor"),
        ForeignKeyConstraint(
            ["previous_id", "product_version_id", "store_id"],
            [
                "product_data_decisions.id",
                "product_data_decisions.product_version_id",
                "product_data_decisions.store_id",
            ],
        ),
        ForeignKeyConstraint(
            ["evidence_bundle_id", "store_id"], ["evidence_bundles.id", "evidence_bundles.store_id"]
        ),
        Index(
            "uq_product_data_first",
            "product_version_id",
            "store_id",
            unique=True,
            postgresql_where=text("previous_id IS NULL"),
        ),
    )

    id: Mapped[UUID] = mapped_column(primary_key=True, default=uuid4)
    product_version_id: Mapped[UUID] = mapped_column(ForeignKey("product_versions.id"))
    store_id: Mapped[UUID] = mapped_column(ForeignKey("stores.id"))
    outcome: Mapped[str] = mapped_column(String(24))
    actor_user_id: Mapped[UUID] = mapped_column(ForeignKey("users.id"))
    reason: Mapped[str] = mapped_column(String(500))
    evidence_bundle_id: Mapped[UUID]
    previous_id: Mapped[UUID | None]
    request_id: Mapped[UUID]
    decided_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), server_default=func.now())


class StoreListing(Base):
    __tablename__ = "store_listings"
    __table_args__ = (
        UniqueConstraint("store_id", "sku_id", name="uq_store_listing_sku"),
        UniqueConstraint("id", "sku_id", name="uq_store_listing_id_sku"),
        ForeignKeyConstraint(
            ["product_version_id", "sku_id"], ["product_versions.id", "product_versions.sku_id"]
        ),
        CheckConstraint("revision >= 0", name="ck_store_listing_revision"),
    )

    id: Mapped[UUID] = mapped_column(primary_key=True, default=uuid4)
    store_id: Mapped[UUID] = mapped_column(ForeignKey("stores.id"))
    sku_id: Mapped[UUID] = mapped_column(ForeignKey("skus.id"))
    product_version_id: Mapped[UUID]
    enabled: Mapped[bool] = mapped_column(server_default=text("false"))
    revision: Mapped[int] = mapped_column(server_default="0")


class StorePriceVersion(Base):
    __tablename__ = "store_price_versions"
    __table_args__ = (
        ForeignKeyConstraint(
            ["listing_id", "sku_id"], ["store_listings.id", "store_listings.sku_id"]
        ),
        ForeignKeyConstraint(
            ["product_version_id", "sku_id"], ["product_versions.id", "product_versions.sku_id"]
        ),
        CheckConstraint("price_paise >= 0 AND currency = 'INR'", name="ck_store_price_amount"),
        CheckConstraint("starts_at < ends_at", name="ck_store_price_interval"),
        Index("ix_store_price_schedule", "listing_id", "starts_at", "ends_at"),
    )

    id: Mapped[UUID] = mapped_column(primary_key=True, default=uuid4)
    listing_id: Mapped[UUID]
    sku_id: Mapped[UUID]
    product_version_id: Mapped[UUID]
    price_paise: Mapped[int]
    currency: Mapped[str] = mapped_column(String(3))
    starts_at: Mapped[datetime] = mapped_column(DateTime(timezone=True))
    ends_at: Mapped[datetime] = mapped_column(DateTime(timezone=True))
    actor_user_id: Mapped[UUID] = mapped_column(ForeignKey("users.id"))
    reason: Mapped[str] = mapped_column(String(500))
    created_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), server_default=func.now())


class StorePriceSupersession(Base):
    __tablename__ = "store_price_supersessions"

    price_id: Mapped[UUID] = mapped_column(ForeignKey("store_price_versions.id"), primary_key=True)
    effective_at: Mapped[datetime] = mapped_column(DateTime(timezone=True))
    actor_user_id: Mapped[UUID] = mapped_column(ForeignKey("users.id"))
    reason: Mapped[str] = mapped_column(String(500))


class PublicationCommand(Base):
    __tablename__ = "publication_commands"

    actor_user_id: Mapped[UUID] = mapped_column(ForeignKey("users.id"), primary_key=True)
    request_id: Mapped[UUID] = mapped_column(primary_key=True)
    fingerprint: Mapped[str] = mapped_column(String(64))
    result: Mapped[dict[str, object] | None] = mapped_column(JSONB(none_as_null=True))
    created_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), server_default=func.now())
