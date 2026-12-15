from datetime import datetime
from uuid import UUID, uuid4

from sqlalchemy import CheckConstraint, DateTime, ForeignKey, Index, String, func
from sqlalchemy.orm import Mapped, mapped_column

from app.db.base import Base


class SupplierRequest(Base):
    __tablename__ = "supplier_requests"
    __table_args__ = (
        CheckConstraint(
            "status IN ('PENDING','APPROVED','REJECTED')", name="ck_supplier_request_status"
        ),
        CheckConstraint(
            "(status = 'PENDING' AND decided_by IS NULL AND decided_at IS NULL "
            "AND supplier_id IS NULL)"
            " OR (status = 'APPROVED' AND decided_by IS NOT NULL AND decided_at IS NOT NULL "
            "AND supplier_id IS NOT NULL)"
            " OR (status = 'REJECTED' AND decided_by IS NOT NULL AND decided_at IS NOT NULL "
            "AND supplier_id IS NULL)",
            name="ck_supplier_request_decision",
        ),
        Index("ix_supplier_requests_store_status", "store_id", "status", "created_at"),
    )
    id: Mapped[UUID] = mapped_column(primary_key=True, default=uuid4)
    store_id: Mapped[UUID] = mapped_column(ForeignKey("stores.id"))
    requested_by: Mapped[UUID] = mapped_column(ForeignKey("users.id"))
    name: Mapped[str] = mapped_column(String(200))
    normalized_name: Mapped[str] = mapped_column(String(200))
    phone: Mapped[str] = mapped_column(String(40))
    gstin: Mapped[str | None] = mapped_column(String(15))
    address: Mapped[str] = mapped_column(String(500))
    invoice_evidence_id: Mapped[UUID] = mapped_column(ForeignKey("evidence_objects.id"))
    status: Mapped[str] = mapped_column(String(12), server_default="PENDING")
    supplier_id: Mapped[UUID | None] = mapped_column(ForeignKey("suppliers.id"))
    decided_by: Mapped[UUID | None] = mapped_column(ForeignKey("users.id"))
    decision_reason: Mapped[str | None] = mapped_column(String(500))
    decided_at: Mapped[datetime | None] = mapped_column(DateTime(timezone=True))
    created_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), server_default=func.now())
