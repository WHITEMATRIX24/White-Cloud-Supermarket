import json
import re
from asyncio import timeout
from datetime import UTC, datetime
from decimal import Decimal, InvalidOperation
from typing import Annotated, Any, Literal, Protocol
from uuid import UUID

import httpx
from pydantic import StringConstraints, ValidationError

from app.core.config import ProviderSettings, settings
from app.modules.ingestion.fields import CandidateFields, FieldName, SuggestedField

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


async def _read_bounded_json(response: httpx.Response, *, max_bytes: int = 262144) -> Any:
    data = bytearray()
    async for chunk in response.aiter_bytes(chunk_size=16384):
        data.extend(chunk)
        if len(data) > max_bytes:
            raise ProviderError
    return json.loads(data)


def _validated_https_endpoint(config: ProviderSettings) -> str:
    if (
        config.endpoint.scheme != "https"
        or config.endpoint.username
        or config.endpoint.password
    ):
        raise ProviderError
    return str(config.endpoint)


def _append_suggested(
    fields: list[SuggestedField], field: FieldName, value: object, confidence: int
) -> None:
    try:
        fields.append(SuggestedField(field=field, value=value, confidence=confidence))
    except ValidationError:
        return


class JsonBarcodeProvider:
    """Adapter for an operator-configured, authorized barcode gateway."""

    def __init__(self, config: ProviderSettings):
        self.config = config

    async def fetch(self, scheme: str, barcode: str) -> ProviderReply | None:
        config = self.config
        endpoint = _validated_https_endpoint(config)
        headers = {}
        if config.token:
            headers["Authorization"] = f"Bearer {config.token.get_secret_value()}"
        try:
            async with httpx.AsyncClient(follow_redirects=False, trust_env=False) as client:
                async with client.stream(
                    "POST",
                    endpoint,
                    headers=headers,
                    json={"scheme": scheme, "barcode": barcode},
                ) as response:
                    if response.status_code == 404:
                        return None
                    if response.status_code == 429 or response.status_code >= 500:
                        raise TransientProviderError
                    if response.status_code != 200:
                        raise ProviderError
                    payload = await _read_bounded_json(response)
                    return ProviderReply.model_validate(payload)
        except httpx.TimeoutException as error:
            raise TimeoutError from error
        except httpx.TransportError as error:
            raise TransientProviderError from error
        except (ValidationError, ValueError) as error:
            raise ProviderError from error


class OpenFoodFactsProvider:
    """Adapter for the free Open Food Facts v2 grocery product API."""

    _BARCODE_RE = re.compile(r"^[0-9A-Za-z_-]{4,32}$")

    def __init__(self, config: ProviderSettings):
        self.config = config

    async def fetch(self, scheme: str, barcode: str) -> ProviderReply | None:
        endpoint = _validated_https_endpoint(self.config).rstrip("/")
        if not self._BARCODE_RE.fullmatch(barcode):
            return None
        url = (
            f"{endpoint}/{barcode}.json"
            "?fields=code,product_name,brands,product_quantity,product_quantity_unit"
        )
        headers = {
            "User-Agent": "WhiteCloudSupermarket/0.1 (local-dev)",
            "Accept": "application/json",
        }
        try:
            async with httpx.AsyncClient(follow_redirects=False, trust_env=False) as client:
                async with client.stream("GET", url, headers=headers) as response:
                    if response.status_code == 404:
                        return None
                    if response.status_code == 429 or response.status_code >= 500:
                        raise TransientProviderError
                    if response.status_code != 200:
                        raise ProviderError
                    payload = await _read_bounded_json(response)
        except httpx.TimeoutException as error:
            raise TimeoutError from error
        except httpx.TransportError as error:
            raise TransientProviderError from error
        except ValueError as error:
            raise ProviderError from error

        if not isinstance(payload, dict) or payload.get("status") != 1:
            return None
        product = payload.get("product")
        if not isinstance(product, dict):
            return None

        fields: list[SuggestedField] = []
        name = product.get("product_name")
        if isinstance(name, str) and name.strip():
            _append_suggested(fields, "name", name.strip()[:500], 75)
        brands = product.get("brands")
        if isinstance(brands, str) and brands.strip():
            primary_brand = brands.split(",", 1)[0].strip()
            if primary_brand:
                _append_suggested(fields, "brand", primary_brand[:500], 75)
        raw_qty = product.get("product_quantity")
        raw_unit = product.get("product_quantity_unit")
        if raw_qty is not None and isinstance(raw_unit, str) and raw_unit.strip():
            try:
                qty = Decimal(str(raw_qty)).quantize(Decimal("0.0001"))
            except (InvalidOperation, ValueError):
                qty = None
            if qty is not None and qty > 0:
                _append_suggested(fields, "net_quantity", format(qty.normalize(), "f"), 75)
                _append_suggested(fields, "quantity_unit", raw_unit.strip()[:16], 75)
        if fields:
            _append_suggested(fields, "is_packaged_food", True, 75)
            source_ref = product.get("code")
            ref_str = str(source_ref) if isinstance(source_ref, (str, int)) else barcode
            return ProviderReply(fields=fields, source_reference=ref_str[:200])
        return None


def get_barcode_providers() -> list[BarcodeProvider]:
    return [
        OpenFoodFactsProvider(config)
        if config.group == "OPEN" and config.name == "openfoodfacts"
        else JsonBarcodeProvider(config)
        for config in settings.ingestion_barcode_providers
    ]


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
    if settings.gemini_api_key is None:
        return None
    api_key = settings.gemini_api_key.get_secret_value().strip()
    if not api_key:
        return None
    from app.modules.ingestion.gemini import GeminiLabelExtractor

    return GeminiLabelExtractor(
        api_key,
        model=settings.gemini_model,
        timeout_seconds=settings.gemini_timeout_seconds,
    )
