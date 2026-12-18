from datetime import datetime
from uuid import UUID, uuid4

from sqlalchemy import CheckConstraint, DateTime, ForeignKey, Index, String, func
from sqlalchemy.orm import Mapped, mapped_column

from app.db.base import Base


class ProductMedia(Base):
    __tablename__ = "product_media"
    __table_args__ = (
        CheckConstraint(
            "size_bytes > 0 AND display_order >= 0 AND width > 0 AND height > 0"
            " AND state IN ('UPLOADED','APPROVED','PUBLISHED','ARCHIVED')",
            name="ck_product_media_state",
        ),
        Index("ix_product_media_listing", "store_id", "version_id", "state", "display_order"),
    )

    id: Mapped[UUID] = mapped_column(primary_key=True, default=uuid4)
    store_id: Mapped[UUID] = mapped_column(ForeignKey("stores.id"))
    version_id: Mapped[UUID] = mapped_column(ForeignKey("product_versions.id"))
    object_key: Mapped[str] = mapped_column(String(256), unique=True)
    checksum: Mapped[str] = mapped_column(String(64))
    display_order: Mapped[int]
    alt_text: Mapped[str] = mapped_column(String(160))
    width: Mapped[int]
    height: Mapped[int]
    size_bytes: Mapped[int]
    content_type: Mapped[str] = mapped_column(String(32))
    state: Mapped[str] = mapped_column(String(12), server_default="UPLOADED")
    uploaded_by: Mapped[UUID] = mapped_column(ForeignKey("users.id"))
    approved_by: Mapped[UUID | None] = mapped_column(ForeignKey("users.id"))
    created_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), server_default=func.now())


class HomeBanner(Base):
    __tablename__ = "home_banners"
    id: Mapped[UUID] = mapped_column(primary_key=True)
    store_id: Mapped[UUID] = mapped_column(ForeignKey("stores.id"), index=True)
    version_id: Mapped[UUID] = mapped_column(ForeignKey("product_versions.id"))
    created_by: Mapped[UUID] = mapped_column(ForeignKey("users.id"))
    starts_at: Mapped[datetime] = mapped_column(DateTime(timezone=True))
    ends_at: Mapped[datetime] = mapped_column(DateTime(timezone=True))
    stopped: Mapped[bool]
    artwork: Mapped[bytes] = mapped_column(deferred=True)
