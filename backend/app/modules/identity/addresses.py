import re
from datetime import UTC, datetime
from decimal import Decimal
from typing import Annotated, Literal, Self
from uuid import UUID

from pydantic import (
    BaseModel,
    ConfigDict,
    Field,
    StringConstraints,
    field_validator,
    model_validator,
)
from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession

from app.core.problems import CommandProblem
from app.modules.audit.service import record_event
from app.modules.identity.address_models import CustomerAddress
from app.modules.identity.customer_models import CustomerProfile
from app.modules.platform.serviceability import POSTAL_CODE_PATTERN


class AddressFields(BaseModel):
    model_config = ConfigDict(extra="forbid", str_strip_whitespace=True)
    label: Annotated[str, StringConstraints(min_length=1, max_length=40)]
    recipient_name: Annotated[str, StringConstraints(min_length=1, max_length=120)]
    contact_phone: str = Field(min_length=8, max_length=32)
    building: Annotated[str, StringConstraints(min_length=1, max_length=160)]
    street: Annotated[str, StringConstraints(min_length=1, max_length=160)]
    locality: Annotated[str, StringConstraints(min_length=1, max_length=120)]
    landmark: Annotated[str, StringConstraints(max_length=160)] | None = None
    city: Annotated[str, StringConstraints(min_length=1, max_length=100)]
    state: Annotated[str, StringConstraints(min_length=1, max_length=100)]
    postal_code: str = Field(pattern=POSTAL_CODE_PATTERN)
    country_code: Literal["IN"] = "IN"
    latitude: Decimal | None = Field(default=None, ge=-90, le=90, decimal_places=6)
    longitude: Decimal | None = Field(default=None, ge=-180, le=180, decimal_places=6)
    delivery_instructions: Annotated[str, StringConstraints(max_length=500)] | None = None

    @field_validator("contact_phone")
    @classmethod
    def normalize_contact(cls, phone: str) -> str:
        phone = re.sub(r"[ ()-]", "", phone)
        if re.fullmatch(r"[1-9][0-9]{9}", phone):
            phone = "+91" + phone
        if not re.fullmatch(r"\+[1-9][0-9]{7,14}", phone) or (
            phone.startswith("+91") and not re.fullmatch(r"\+91[1-9][0-9]{9}", phone)
        ):
            raise ValueError("Use a ten-digit Indian number or an international E.164 number")
        return phone

    @field_validator("*", mode="before")
    @classmethod
    def reject_null_characters(cls, value):
        if isinstance(value, str) and "\x00" in value:
            raise ValueError("Null characters are invalid")
        return value

    @field_validator("country_code", mode="before")
    @classmethod
    def normalize_country(cls, value):
        return value.strip().upper() if isinstance(value, str) else value

    @model_validator(mode="after")
    def coordinate_pair(self) -> Self:
        if (self.latitude is None) != (self.longitude is None):
            raise ValueError("Latitude and longitude must be provided together")
        return self


class AddressCreate(AddressFields):
    is_default: bool = False


class AddressUpdate(AddressFields):
    expected_revision: int = Field(strict=True, ge=1, le=2_147_483_647)


class AddressRevision(BaseModel):
    model_config = ConfigDict(extra="forbid")
    expected_revision: int = Field(strict=True, ge=1, le=2_147_483_647)


class AddressResult(BaseModel):
    model_config = ConfigDict(from_attributes=True)
    id: UUID
    revision: int
    is_default: bool
    archived_at: datetime | None


class AddressView(AddressFields, AddressResult):
    model_config = ConfigDict(from_attributes=True)
    created_at: datetime
    updated_at: datetime


async def list_addresses(
    db: AsyncSession,
    owner_id: UUID,
    *,
    include_archived: bool,
    after: UUID | None,
    limit: int,
) -> list[CustomerAddress]:
    query = select(CustomerAddress).where(CustomerAddress.customer_id == owner_id)
    if not include_archived:
        query = query.where(CustomerAddress.archived_at.is_(None))
    if after:
        query = query.where(CustomerAddress.id > after)
    return list(await db.scalars(query.order_by(CustomerAddress.id).limit(limit)))


async def owned_address(
    db: AsyncSession,
    owner_id: UUID,
    address_id: UUID,
    *,
    active: bool = False,
) -> CustomerAddress:
    stmt = select(CustomerAddress).where(
        CustomerAddress.customer_id == owner_id,
        CustomerAddress.id == address_id,
    )
    if active:
        stmt = stmt.where(CustomerAddress.archived_at.is_(None))
    address = await db.scalar(stmt.execution_options(populate_existing=True))
    if address is None:
        raise CommandProblem(404, "ADDRESS_NOT_FOUND")
    return address


async def lock_address_owner(db: AsyncSession, owner_id: UUID) -> None:
    owner = await db.get(CustomerProfile, owner_id, with_for_update={"key_share": True})
    if owner is None:
        raise CommandProblem(404, "CUSTOMER_PROFILE_NOT_FOUND")


async def _clear_default(db: AsyncSession, owner_id: UUID, now: datetime) -> None:
    default = await db.scalar(
        select(CustomerAddress).where(
            CustomerAddress.customer_id == owner_id,
            CustomerAddress.is_default,
        )
    )
    if default:
        default.is_default = False
        default.revision += 1
        default.updated_at = now
        await db.flush()


async def create_address(
    db: AsyncSession,
    owner_id: UUID,
    key: UUID,
    body: AddressCreate,
) -> AddressResult:
    await lock_address_owner(db, owner_id)
    if body.is_default:
        await _clear_default(db, owner_id, datetime.now(UTC))
    address = CustomerAddress(customer_id=owner_id, **body.model_dump())
    db.add(address)
    await db.flush()
    return _address_event(db, address, key, "create")


async def change_address(
    db: AsyncSession,
    owner_id: UUID,
    address_id: UUID,
    key: UUID,
    action: Literal["update", "default", "archive"],
    body: AddressUpdate | AddressRevision,
) -> AddressResult:
    await lock_address_owner(db, owner_id)
    address = await owned_address(db, owner_id, address_id, active=True)
    if address.revision != body.expected_revision:
        raise CommandProblem(409, "ADDRESS_REVISION_CONFLICT")
    now = datetime.now(UTC)
    if action == "update" and isinstance(body, AddressUpdate):
        for field, value in body.model_dump(exclude={"expected_revision"}).items():
            setattr(address, field, value)
    elif action == "archive":
        address.archived_at = now
        address.is_default = False
    elif action == "default" and not address.is_default:
        await _clear_default(db, owner_id, now)
        address.is_default = True
    address.revision += 1
    address.updated_at = now
    await db.flush()
    return _address_event(db, address, key, action)


def _address_event(db: AsyncSession, row: CustomerAddress, key: UUID, action: str) -> AddressResult:
    record_event(
        db,
        action=f"identity.address.{action}",
        outcome="SUCCESS",
        target_type="customer_address",
        target_id=row.id,
        actor_user_id=row.customer_id,
        request_id=key,
        facts={"revision": str(row.revision)},
    )
    return AddressResult.model_validate(row)
