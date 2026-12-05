import json
from asyncio import timeout
from datetime import UTC, datetime
from typing import Annotated, Literal, Protocol
from uuid import UUID

import httpx
from pydantic import StringConstraints, ValidationError

from app.core.config import ProviderSettings, settings
from app.modules.ingestion.fields import CandidateFields, SuggestedField

LookupStatus = Literal["MATCH", "NOT_FOUND", "TIMEOUT", "ERROR", "DISABLED"]


class ProviderReply(CandidateFields):
    source_reference: (
        Annotated[str, StringConstraints(pattern=r"^[A-Za-z0-9._:-]{1,200}$")] | None
    ) = None
    raw_reference: Annotated[str, StringConstraints(pattern=r"^[A-Za-z0-9._:-]{1,200}$")] | None = (
        None
    )


class LookupResult(ProviderReply):
    provider: str
    source: Literal["APPROVED", "PENDING", "SUPPLIER", "PROVIDER"]
    status: LookupStatus
    retrieved_at: datetime
    trusted: bool = False
    error_code: str | None = None
    version_id: UUID | None = None
    draft_id: UUID | None = None
    sku_id: UUID | None = None
    supplier_id: UUID | None = None


class TransientProviderError(Exception):
    pass


class ProviderError(Exception):
    pass


class BarcodeProvider(Protocol):
    config: ProviderSettings

    async def fetch(self, scheme: str, barcode: str) -> ProviderReply | None: ...


class JsonBarcodeProvider:
    """Adapter for an operator-configured, authorized barcode gateway."""

    def __init__(self, config: ProviderSettings):
        self.config = config

    async def fetch(self, scheme: str, barcode: str) -> ProviderReply | None:
        config = self.config
        if (
            config.endpoint.scheme != "https"
            or config.endpoint.username
            or config.endpoint.password
        ):
            raise ProviderError
        headers = {}
        if config.token:
            headers["Authorization"] = f"Bearer {config.token.get_secret_value()}"
        try:
            async with httpx.AsyncClient(follow_redirects=False, trust_env=False) as client:
                async with client.stream(
                    "POST",
                    str(config.endpoint),
                    headers=headers,
                    json={"scheme": scheme, "barcode": barcode},
                ) as response:
                    if response.status_code == 404:
                        return None
                    if response.status_code == 429 or response.status_code >= 500:
                        raise TransientProviderError
                    if response.status_code != 200:
                        raise ProviderError
                    data = bytearray()
                    async for chunk in response.aiter_bytes(chunk_size=16384):
                        data.extend(chunk)
                        if len(data) > 262144:
                            raise ProviderError
                    return ProviderReply.model_validate(json.loads(data))
        except httpx.TimeoutException as error:
            raise TimeoutError from error
        except httpx.TransportError as error:
            raise TransientProviderError from error
        except (ValidationError, ValueError) as error:
            raise ProviderError from error


def get_barcode_providers() -> list[BarcodeProvider]:
    return [JsonBarcodeProvider(config) for config in settings.ingestion_barcode_providers]


def result(
    provider: str,
    source: Literal["APPROVED", "PENDING", "SUPPLIER", "PROVIDER"],
    status: LookupStatus,
    **details,
) -> LookupResult:
    return LookupResult(
        provider=provider, source=source, status=status, retrieved_at=datetime.now(UTC), **details
    )


def enabled(config: ProviderSettings) -> bool:
    return (
        config.enabled
        and config.authorized
        and (config.group == "OPEN" or bool(config.token and config.token.get_secret_value()))
    )


async def fetch_result(provider: BarcodeProvider, scheme: str, barcode: str) -> LookupResult:
    config = provider.config
    if not enabled(config):
        return result(config.name, "PROVIDER", "DISABLED")
    for _ in range(2):
        try:
            async with timeout(config.timeout_seconds):
                reply = await provider.fetch(scheme, barcode)
        except TimeoutError:
            failure = result(config.name, "PROVIDER", "TIMEOUT", error_code="PROVIDER_TIMEOUT")
        except TransientProviderError:
            failure = result(config.name, "PROVIDER", "ERROR", error_code="PROVIDER_UNAVAILABLE")
        except ProviderError:
            return result(config.name, "PROVIDER", "ERROR", error_code="PROVIDER_RESPONSE_REJECTED")
        else:
            if reply is None or not reply.fields:
                return result(config.name, "PROVIDER", "NOT_FOUND")
            return result(
                config.name,
                "PROVIDER",
                "MATCH",
                trusted=config.trusted,
                fields=reply.fields,
                source_reference=reply.source_reference,
                raw_reference=reply.raw_reference if config.allow_raw_reference else None,
            )
    return failure


class LabelExtractor(Protocol):
    name: str

    async def extract(self, content: bytes, content_type: str) -> list[SuggestedField]: ...


def get_label_extractor() -> LabelExtractor | None:
    return None
