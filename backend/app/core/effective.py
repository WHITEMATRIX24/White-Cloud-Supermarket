from datetime import UTC
from typing import Annotated, Self

from pydantic import AwareDatetime, BaseModel, ConfigDict, Field, StringConstraints, model_validator

from app.core.problems import CommandProblem

Reason = Annotated[str, StringConstraints(strip_whitespace=True, min_length=1, max_length=500)]
Revision = Annotated[int, Field(strict=True, ge=0, le=2_147_483_646)]


class ConfigBody(BaseModel):
    model_config = ConfigDict(extra="forbid")
    expected_revision: Revision
    reason: Reason


class TimeRange(BaseModel):
    starts_at: AwareDatetime
    ends_at: AwareDatetime

    @model_validator(mode="after")
    def check_period(self) -> Self:
        if self.starts_at >= self.ends_at:
            raise ValueError("Start must precede end")
        self.starts_at = self.starts_at.astimezone(UTC)
        self.ends_at = self.ends_at.astimezone(UTC)
        return self


class EffectiveConfig(ConfigBody, TimeRange):
    pass


def next_revision(expected: int, current: int | None) -> int:
    latest = current or 0
    if expected != latest:
        raise CommandProblem(409, "CONFIG_REVISION_CONFLICT")
    return latest + 1
