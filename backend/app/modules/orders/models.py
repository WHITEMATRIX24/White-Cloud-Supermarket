from datetime import datetime
from enum import StrEnum
from uuid import UUID, uuid4

from sqlalchemy import (
    BigInteger,
    CheckConstraint,
    DateTime,
    ForeignKey,
    ForeignKeyConstraint,
    Index,
    String,
    UniqueConstraint,
    false,
    func,
    text,
)
from sqlalchemy.dialects.postgresql import JSONB
from sqlalchemy.orm import Mapped, mapped_column

from app.db.base import Base


class OrderState(StrEnum):
    PENDING_PAYMENT = "PENDING_PAYMENT"
    PAYMENT_EXPIRED = "PAYMENT_EXPIRED"
    CANCELLED = "CANCELLED"
    CONFIRMED = "CONFIRMED"
    PICKING = "PICKING"
    PACKED = "PACKED"
    CANCEL_REQUESTED = "CANCEL_REQUESTED"
    OUT_FOR_DELIVERY = "OUT_FOR_DELIVERY"
    DELIVERED = "DELIVERED"
    DELIVERY_FAILED = "DELIVERY_FAILED"
    RETURN_RECEIVED = "RETURN_RECEIVED"
    CLOSED_FAILED = "CLOSED_FAILED"


ORDER_STATES = tuple(member.value for member in OrderState)
AMOUNT_CHECK = (
    "merchandise_paise >= 0 AND delivery_fee_paise >= 0 AND tax_added_paise >= 0"
    " AND tax_paise >= tax_added_paise"
    " AND payable_paise = merchandise_paise + delivery_fee_paise + tax_added_paise"
)
ADDRESS_SCOPE = ["customer_addresses.id", "customer_addresses.customer_id"]
AREA_SCOPE = ["store_service_areas.store_id", "store_service_areas.service_area_id"]


class Cart(Base):
    __tablename__ = "carts"
    __table_args__ = (
        UniqueConstraint("id", "customer_id", name="uq_cart_owner"),
        ForeignKeyConstraint(["address_id", "customer_id"], ADDRESS_SCOPE),
        CheckConstraint(
            "revision > 0 AND status IN ('ACTIVE','CHECKED_OUT') AND channel IN ('APP','PHONE')",
            name="ck_cart_state",
        ),
        Index(
            "uq_active_customer_cart",
            "customer_id",
            unique=True,
            postgresql_where=text("status = 'ACTIVE' AND channel = 'APP'"),
        ),
    )
    id: Mapped[UUID] = mapped_column(primary_key=True, default=uuid4)
    customer_id: Mapped[UUID] = mapped_column(ForeignKey("customer_profiles.user_id"))
    store_id: Mapped[UUID] = mapped_column(ForeignKey("stores.id"))
    address_id: Mapped[UUID]
    channel: Mapped[str] = mapped_column(String(8), server_default="APP")
    status: Mapped[str] = mapped_column(String(16), server_default="ACTIVE")
    revision: Mapped[int] = mapped_column(server_default="1")
    created_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), server_default=func.now())
    updated_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), server_default=func.now())


class CartItem(Base):
    __tablename__ = "cart_items"
    __table_args__ = (
        CheckConstraint(
            "quantity BETWEEN 1 AND 99 AND advisory_price_paise >= 0", name="ck_cart_items_quantity"
        ),
    )
    cart_id: Mapped[UUID] = mapped_column(ForeignKey("carts.id"), primary_key=True)
    sku_id: Mapped[UUID] = mapped_column(ForeignKey("skus.id"), primary_key=True)
    quantity: Mapped[int]
    advisory_price_paise: Mapped[int] = mapped_column(BigInteger)
    display_snapshot: Mapped[dict | None] = mapped_column(JSONB)


class CommerceAmounts:
    merchandise_paise: Mapped[int] = mapped_column(BigInteger)
    delivery_fee_paise: Mapped[int] = mapped_column(BigInteger)
    tax_paise: Mapped[int] = mapped_column(BigInteger)
    tax_added_paise: Mapped[int] = mapped_column(BigInteger)
    payable_paise: Mapped[int] = mapped_column(BigInteger)


class CheckoutQuote(CommerceAmounts, Base):
    __tablename__ = "checkout_quotes"
    __table_args__ = (
        UniqueConstraint("id", "customer_id", "store_id", "service_area_id", name="uq_quote_scope"),
        ForeignKeyConstraint(["cart_id", "customer_id"], ["carts.id", "carts.customer_id"]),
        ForeignKeyConstraint(["address_id", "customer_id"], ADDRESS_SCOPE),
        ForeignKeyConstraint(["store_id", "service_area_id"], AREA_SCOPE),
        CheckConstraint(AMOUNT_CHECK, name="ck_checkout_quote_amounts"),
        CheckConstraint(
            "cart_revision > 0 AND address_revision > 0 AND created_at < expires_at"
            " AND window_start < window_end",
            name="ck_checkout_quote_bounds",
        ),
        Index("ix_checkout_quotes_owner", "customer_id", "id"),
    )
    id: Mapped[UUID] = mapped_column(primary_key=True, default=uuid4)
    customer_id: Mapped[UUID]
    cart_id: Mapped[UUID]
    cart_revision: Mapped[int]
    address_id: Mapped[UUID]
    address_revision: Mapped[int]
    store_id: Mapped[UUID]
    service_area_id: Mapped[UUID]
    capacity_policy_id: Mapped[UUID] = mapped_column(ForeignKey("capacity_policies.id"))
    window_start: Mapped[datetime] = mapped_column(DateTime(timezone=True))
    window_end: Mapped[datetime] = mapped_column(DateTime(timezone=True))
    snapshot: Mapped[dict] = mapped_column(JSONB)
    created_at: Mapped[datetime] = mapped_column(DateTime(timezone=True))
    expires_at: Mapped[datetime] = mapped_column(DateTime(timezone=True))


class Order(CommerceAmounts, Base):
    __tablename__ = "orders"
    __table_args__ = (
        UniqueConstraint("id", "store_id", name="uq_order_store"),
        UniqueConstraint("quote_id", name="uq_order_accepted_quote"),
        ForeignKeyConstraint(
            ["quote_id", "customer_id", "store_id", "service_area_id"],
            [
                "checkout_quotes.id",
                "checkout_quotes.customer_id",
                "checkout_quotes.store_id",
                "checkout_quotes.service_area_id",
            ],
        ),
        CheckConstraint(
            f"status IN {ORDER_STATES} AND revision > 0 AND channel IN ('APP','PHONE')",
            name="ck_orders_state",
        ),
        CheckConstraint(AMOUNT_CHECK, name="ck_orders_amounts"),
        CheckConstraint(
            "created_at < reservation_deadline AND window_start < window_end",
            name="ck_orders_bounds",
        ),
        Index("ix_orders_customer_id", "customer_id", "id"),
        Index("ix_orders_store_id", "store_id", "id"),
        Index(
            "ix_orders_pending_deadline",
            "reservation_deadline",
            "id",
            postgresql_where=text("status = 'PENDING_PAYMENT'"),
        ),
    )
    id: Mapped[UUID] = mapped_column(primary_key=True, default=uuid4)
    public_ref: Mapped[str] = mapped_column(String(36), unique=True)
    customer_id: Mapped[UUID]
    store_id: Mapped[UUID]
    service_area_id: Mapped[UUID]
    quote_id: Mapped[UUID]
    channel: Mapped[str] = mapped_column(String(8), server_default="APP")
    status: Mapped[str] = mapped_column(String(24), server_default="PENDING_PAYMENT")
    revision: Mapped[int] = mapped_column(server_default="1")
    safety_blocked: Mapped[bool] = mapped_column(server_default=false())
    address_snapshot: Mapped[dict] = mapped_column(JSONB)
    delivery_tax_snapshot: Mapped[dict] = mapped_column(JSONB)
    window_start: Mapped[datetime] = mapped_column(DateTime(timezone=True))
    window_end: Mapped[datetime] = mapped_column(DateTime(timezone=True))
    reservation_deadline: Mapped[datetime] = mapped_column(DateTime(timezone=True))
    late_payment_until: Mapped[datetime] = mapped_column(DateTime(timezone=True))
    confirmed_at: Mapped[datetime | None] = mapped_column(DateTime(timezone=True))
    created_at: Mapped[datetime] = mapped_column(DateTime(timezone=True))
    updated_at: Mapped[datetime] = mapped_column(DateTime(timezone=True))


class OrderItem(Base):
    __tablename__ = "order_items"
    __table_args__ = (
        ForeignKeyConstraint(["order_id", "store_id"], ["orders.id", "orders.store_id"]),
        ForeignKeyConstraint(
            ["product_version_id", "sku_id"], ["product_versions.id", "product_versions.sku_id"]
        ),
        ForeignKeyConstraint(
            ["label_version_id", "sku_id"],
            ["product_label_versions.id", "product_label_versions.sku_id"],
        ),
        Index(
            "uq_order_item_direct_sku",
            "order_id",
            "sku_id",
            unique=True,
            postgresql_where=text("combo_sku_id IS NULL"),
        ),
        Index(
            "uq_order_item_combo_sku",
            "order_id",
            "sku_id",
            "combo_sku_id",
            unique=True,
            postgresql_where=text("combo_sku_id IS NOT NULL"),
        ),
        CheckConstraint(
            "(combo_sku_id IS NULL) = (combo_name IS NULL)", name="ck_order_item_combo_pair"
        ),
        UniqueConstraint(
            "id", "order_id", "store_id", "sku_id", "product_version_id", name="uq_order_item_scope"
        ),
        CheckConstraint(
            "quantity > 0 AND cancelled_quantity >= 0 AND fulfilled_quantity >= 0"
            " AND cancelled_quantity + fulfilled_quantity <= quantity",
            name="ck_order_item_quantity",
        ),
        CheckConstraint(
            "unit_price_paise >= 0 AND unit_price_paise <= mrp_paise AND gross_paise >= 0",
            name="ck_order_item_amounts",
        ),
    )
    id: Mapped[UUID] = mapped_column(primary_key=True, default=uuid4)
    order_id: Mapped[UUID]
    store_id: Mapped[UUID]
    sku_id: Mapped[UUID]
    product_version_id: Mapped[UUID]
    label_version_id: Mapped[UUID]
    price_version_id: Mapped[UUID] = mapped_column(ForeignKey("store_price_versions.id"))
    combo_sku_id: Mapped[UUID | None] = mapped_column(ForeignKey("skus.id"))
    combo_name: Mapped[str | None] = mapped_column(String(200))
    name: Mapped[str] = mapped_column(String(200))
    quantity: Mapped[int]
    cancelled_quantity: Mapped[int] = mapped_column(server_default="0")
    fulfilled_quantity: Mapped[int] = mapped_column(server_default="0")
    unit_price_paise: Mapped[int] = mapped_column(BigInteger)
    mrp_paise: Mapped[int] = mapped_column(BigInteger)
    gross_paise: Mapped[int] = mapped_column(BigInteger)
    tax_snapshot: Mapped[dict] = mapped_column(JSONB)


class OrderHistory(Base):
    __tablename__ = "order_state_history"
    __table_args__ = (
        UniqueConstraint("order_id", "revision", name="uq_order_history_revision"),
        CheckConstraint(
            f"to_status IN {ORDER_STATES} AND revision > 0", name="ck_order_history_state"
        ),
    )
    id: Mapped[UUID] = mapped_column(primary_key=True, default=uuid4)
    order_id: Mapped[UUID] = mapped_column(ForeignKey("orders.id"))
    revision: Mapped[int]
    from_status: Mapped[str | None] = mapped_column(String(24))
    to_status: Mapped[str] = mapped_column(String(24))
    reason: Mapped[str] = mapped_column(String(80))
    actor_id: Mapped[UUID | None] = mapped_column(ForeignKey("users.id"))
    request_id: Mapped[UUID]
    created_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), server_default=func.now())


class OrderException(Base):
    __tablename__ = "order_exceptions"
    __table_args__ = (
        ForeignKeyConstraint(["order_id", "store_id"], ["orders.id", "orders.store_id"]),
        UniqueConstraint("order_id", "code", "resource_id", name="uq_order_exception_scope"),
        CheckConstraint("short_units > 0", name="ck_order_exception_short_units"),
        Index("ix_order_exceptions_store", "store_id", "id"),
    )
    id: Mapped[UUID] = mapped_column(primary_key=True, default=uuid4)
    order_id: Mapped[UUID]
    store_id: Mapped[UUID]
    code: Mapped[str] = mapped_column(String(48))
    short_units: Mapped[int | None]
    resource_id: Mapped[UUID]
    request_id: Mapped[UUID]
    created_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), server_default=func.now())
