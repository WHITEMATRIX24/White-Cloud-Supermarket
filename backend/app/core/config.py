from functools import lru_cache
from typing import Annotated, Literal
from uuid import UUID

from pydantic import (
    AnyHttpUrl,
    BaseModel,
    ConfigDict,
    Field,
    SecretStr,
    StringConstraints,
    field_validator,
)
from pydantic_settings import BaseSettings, SettingsConfigDict


class ProviderSettings(BaseModel):
    model_config = ConfigDict(extra="forbid")
    name: Annotated[str, StringConstraints(pattern=r"^[a-zA-Z0-9_-]{1,64}$")]
    group: Literal["GS1", "OPEN", "LICENSED"]
    endpoint: AnyHttpUrl
    token: SecretStr | None = None
    enabled: bool = False
    authorized: bool = False
    trusted: bool = False
    allow_raw_reference: bool = False
    ttl_seconds: int = Field(default=900, ge=1, le=86400)
    timeout_seconds: float = Field(default=2, gt=0, le=3)


class Settings(BaseSettings):
    model_config = SettingsConfigDict(env_file=".env", extra="ignore")

    app_name: str = "White Cloud API"
    app_env: str = "local"
    api_v1_prefix: str = "/v1"
    secret_key: str = Field(default="local-only-change-me", min_length=16)
    access_token_ttl_minutes: int = Field(default=15, ge=1, le=60)
    refresh_token_ttl_days: int = Field(default=30, ge=1, le=90)
    staff_mfa_encryption_key: SecretStr | None = None
    customer_otp_secret: SecretStr | None = None
    ingestion_barcode_providers: list[ProviderSettings] = Field(default_factory=list, max_length=4)

    @field_validator("ingestion_barcode_providers")
    @classmethod
    def unique_provider_names(cls, providers: list[ProviderSettings]) -> list[ProviderSettings]:
        if len({provider.name for provider in providers}) != len(providers):
            raise ValueError("Barcode provider names must be unique")
        return providers

    database_url: str = (
        "postgresql+asyncpg://whitecloud:whitecloud_dev_only@localhost:5432/whitecloud"
    )
    redis_url: str = "redis://localhost:6379/0"
    celery_broker_url: str = "redis://localhost:6379/1"
    celery_result_backend: str = "redis://localhost:6379/2"
    inventory_expiry_interval_seconds: int = Field(default=900, ge=60, le=86400)
    inventory_reconciliation_interval_seconds: int = Field(default=86400, ge=300, le=604800)
    inventory_near_expiry_days: int = Field(default=7, ge=1, le=90)
    commerce_checkout_enabled: bool = False
    checkout_payment_provider: Literal["disabled", "local", "razorpay_test"] = "disabled"
    checkout_payment_webhook_secret: SecretStr | None = None
    checkout_razorpay_test_key_id: str | None = None
    checkout_razorpay_test_key_secret: SecretStr | None = None
    checkout_razorpay_test_account_id: str | None = None
    payment_reconciliation_seconds: int = Field(default=900, ge=60, le=86400)
    payment_manager_refund_limit_paise: int = Field(default=250_000, ge=0)
    assisted_checkout_enabled: bool = False
    assisted_sms_local_enabled: bool = False
    assisted_hold_minutes: int = Field(default=30, ge=1, le=60)
    assisted_session_minutes: int = Field(default=20, ge=5, le=60)
    assisted_max_order_paise: int = Field(default=1_000_000, gt=0)
    assisted_pay_at_door_store_ids: list[UUID] = Field(default_factory=list)
    delivery_otp_secret: SecretStr | None = None
    delivery_max_attempts: int = Field(default=2, ge=1, le=5)
    notification_sms_provider: Literal["disabled", "local", "msg91"] = "disabled"
    notification_max_attempts: int = Field(default=5, ge=1, le=10)
    msg91_auth_key: SecretStr | None = None
    msg91_callback_token: SecretStr | None = None
    msg91_sender_header: str | None = None
    msg91_login_otp_template: str | None = None
    msg91_delivery_otp_template: str | None = None
    msg91_payment_link_template: str | None = None
    msg91_timeout_seconds: float = Field(default=4, gt=0, le=10)
    checkout_quote_minutes: int = Field(default=5, ge=1, le=15)
    checkout_hold_minutes: int = Field(default=10, ge=1, le=30)
    checkout_late_payment_grace_minutes: int = Field(default=5, ge=0, le=15)
    commerce_sweep_seconds: int = Field(default=60, ge=15, le=300)
    cors_origins: str = "http://localhost:3000,http://localhost:3001"
    s3_endpoint_url: str = "http://localhost:9000"
    s3_bucket: str = "white-cloud-local"
    s3_access_key: str
    s3_secret_key: str
    s3_region: str = "ap-south-1"

    @property
    def cors_origin_list(self) -> list[str]:
        return [origin.strip() for origin in self.cors_origins.split(",") if origin.strip()]


@lru_cache
def get_settings() -> Settings:
    return Settings()


settings = get_settings()
