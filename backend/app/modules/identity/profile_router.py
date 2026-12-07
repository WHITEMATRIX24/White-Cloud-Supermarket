from datetime import datetime
from typing import Annotated
from uuid import UUID

from fastapi import APIRouter, Depends
from pydantic import BaseModel, ConfigDict, Field, StringConstraints

from app.core.idempotency import commit_command
from app.core.problems import CommandProblem
from app.modules.catalogue.router import WRITE_ERRORS, Db, RequestId, WorkflowRoute
from app.modules.identity.address_router import Customer, private_address_response
from app.modules.identity.customer_models import CustomerProfile

router = APIRouter(
    prefix="/customer",
    route_class=WorkflowRoute,
    tags=["customer profile"],
    dependencies=[Depends(private_address_response)],
    responses=WRITE_ERRORS,
)


class ProfileView(BaseModel):
    model_config = ConfigDict(from_attributes=True)
    user_id: UUID
    display_name: str | None
    phone_verified_at: datetime
    revision: int


class ProfileChange(BaseModel):
    model_config = ConfigDict(extra="forbid")
    expected_revision: int = Field(strict=True, ge=1)
    display_name: (
        Annotated[str, StringConstraints(strip_whitespace=True, min_length=1, max_length=120)]
        | None
    )


@router.get("/profile")
async def customer_profile(db: Db, actor: Customer) -> ProfileView:
    return ProfileView.model_validate(await db.get(CustomerProfile, actor.user_id))


@router.put("/profile")
async def update_customer_profile(
    body: ProfileChange, key: RequestId, db: Db, actor: Customer
) -> ProfileView:
    async def update() -> ProfileView:
        profile = await db.get(
            CustomerProfile, actor.user_id, with_for_update=True, populate_existing=True
        )
        if profile is None:
            raise CommandProblem(404, "CUSTOMER_PROFILE_NOT_FOUND")
        if profile.revision != body.expected_revision:
            raise CommandProblem(409, "CUSTOMER_PROFILE_REVISION_CONFLICT")
        profile.display_name = body.display_name
        profile.revision += 1
        return ProfileView.model_validate(profile)

    return await commit_command(
        db, actor.user_id, key, "customer:profile", body, ProfileView, update
    )
