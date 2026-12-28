from datetime import UTC, datetime, timedelta
from typing import Literal
from uuid import UUID

from fastapi import APIRouter
from pydantic import BaseModel
from sqlalchemy import exists, select, text
from sqlalchemy.dialects.postgresql import insert

from app.core.problems import CommandProblem
from app.modules.catalogue.router import Actor, Db, WorkflowRoute
from app.modules.delivery.models import DeliveryTask
from app.modules.fulfilment.models import PickTask
from app.modules.identity.models import User, UserRole
from app.modules.identity.staff_models import AuthSession, StaffAvailability
from app.modules.platform.models import Store

router = APIRouter(route_class=WorkflowRoute, tags=["staff availability"])
Role = Literal["PICKER_PACKER", "RIDER"]
Status = Literal["AVAILABLE", "ON_BREAK", "OFFLINE"]
LEASE = timedelta(minutes=5)


class AvailabilityInput(BaseModel):
    status: Status


class AvailabilityView(BaseModel):
    status: Literal["AVAILABLE", "ON_BREAK", "OFFLINE", "BUSY"]
    preference: Status
    expires_at: datetime | None = None


def busy_conditions(user_id):
    return (
        exists(
            select(PickTask.id).where(
                PickTask.picker_id == user_id,
                PickTask.state.in_(("ASSIGNED", "PICKING")),
            )
        ),
        exists(
            select(DeliveryTask.id).where(
                DeliveryTask.rider_id == user_id,
                DeliveryTask.state.in_(
                    ("ASSIGNED", "ACCEPTED", "OUT_FOR_DELIVERY", "DELIVERY_FAILED")
                ),
            )
        ),
    )


async def authorize(db, actor, store, role):
    if actor.session_id is None or not await db.scalar(
        select(UserRole.id)
        .join(User, User.id == UserRole.user_id)
        .join(Store, Store.id == UserRole.store_id)
        .where(
            UserRole.user_id == actor.user_id,
            UserRole.store_id == store,
            UserRole.role_code == role,
            UserRole.revoked_at.is_(None),
            User.status == "ACTIVE",
            Store.is_active.is_(True),
        )
    ):
        raise CommandProblem(403, "STAFF_AVAILABILITY_SCOPE_DENIED")


async def view(db, actor, store, role):
    now = datetime.now(UTC)
    row = await db.get(StaffAvailability, actor.user_id, populate_existing=True)
    preference = "OFFLINE"
    expiry = None
    if (
        row
        and row.store_id == store
        and row.role_code == role
        and row.session_id == actor.session_id
    ):
        if row.expires_at > now:
            preference = row.status
            expiry = row.expires_at
    pick, rider = busy_conditions(actor.user_id)
    busy = await db.scalar(select(pick | rider))
    return AvailabilityView(
        status="BUSY" if busy else preference, preference=preference, expires_at=expiry
    )


@router.get("/staff/stores/{store}/availability/{role}")
async def get_availability(store: UUID, role: Role, db: Db, actor: Actor) -> AvailabilityView:
    await authorize(db, actor, store, role)
    return await view(db, actor, store, role)


@router.put("/staff/stores/{store}/availability/{role}")
async def set_availability(
    store: UUID, role: Role, body: AvailabilityInput, db: Db, actor: Actor
) -> AvailabilityView:
    await db.execute(text("SELECT pg_advisory_xact_lock(573947201)"))
    await authorize(db, actor, store, role)
    values = dict(
        user_id=actor.user_id,
        store_id=store,
        role_code=role,
        session_id=actor.session_id,
        status=body.status,
        expires_at=datetime.now(UTC) + LEASE,
    )
    await db.execute(
        insert(StaffAvailability)
        .values(**values)
        .on_conflict_do_update(
            index_elements=[StaffAvailability.user_id],
            set_={k: v for k, v in values.items() if k != "user_id"},
        )
    )
    result = await view(db, actor, store, role)
    await db.commit()
    return result


@router.post("/staff/stores/{store}/availability/{role}/heartbeat")
async def heartbeat(store: UUID, role: Role, db: Db, actor: Actor) -> AvailabilityView:
    await db.execute(text("SELECT pg_advisory_xact_lock(573947201)"))
    await authorize(db, actor, store, role)
    row = await db.get(StaffAvailability, actor.user_id, populate_existing=True)
    now = datetime.now(UTC)
    if (
        row
        and row.store_id == store
        and row.role_code == role
        and row.session_id == actor.session_id
        and row.status == "AVAILABLE"
        and row.expires_at > now
    ):
        row.expires_at = now + LEASE
        await db.flush()
    result = await view(db, actor, store, role)
    await db.commit()
    return result


async def available_staff(db, store, role):
    now = datetime.now(UTC)
    pick, rider = busy_conditions(User.id)
    return list(
        await db.scalars(
            select(User.id)
            .join(UserRole, UserRole.user_id == User.id)
            .join(StaffAvailability, StaffAvailability.user_id == User.id)
            .join(AuthSession, AuthSession.id == StaffAvailability.session_id)
            .where(
                User.account_type == "STAFF",
                User.status == "ACTIVE",
                UserRole.store_id == store,
                UserRole.role_code == role,
                UserRole.revoked_at.is_(None),
                StaffAvailability.store_id == store,
                StaffAvailability.role_code == role,
                StaffAvailability.status == "AVAILABLE",
                StaffAvailability.expires_at > now,
                AuthSession.user_id == User.id,
                AuthSession.revoked_at.is_(None),
                AuthSession.expires_at > now,
                ~pick,
                ~rider,
            )
            .order_by(User.id)
        )
    )
