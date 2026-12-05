from functools import lru_cache

from pydantic import Field
from pydantic_settings import BaseSettings, SettingsConfigDict


class Settings(BaseSettings):
    model_config = SettingsConfigDict(env_file=".env", extra="ignore")

    app_name: str = "White Cloud API"
    app_env: str = "local"
    api_v1_prefix: str = "/v1"
    secret_key: str = Field(default="local-only-change-me", min_length=16)
    database_url: str = "postgresql+asyncpg://whitecloud:whitecloud_dev_only@localhost:5432/whitecloud"
    redis_url: str = "redis://localhost:6379/0"
    celery_broker_url: str = "redis://localhost:6379/1"
    celery_result_backend: str = "redis://localhost:6379/2"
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
