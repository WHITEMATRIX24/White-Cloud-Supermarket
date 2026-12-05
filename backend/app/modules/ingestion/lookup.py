import json
from datetime import UTC, datetime, timedelta
from hashlib import sha256
from uuid import UUID

from pydantic import ValidationError
from sqlalchemy import BigInteger, cast, func, select
from sqlalchemy.dialects.postgresql import insert
from sqlalchemy.ext.asyncio import AsyncSession

from app.core.problems import CommandProblem
from app.modules.catalogue.barcodes import BarcodeScheme, normalize_barcode
from app.modules.catalogue.intake import intake_snapshot, intake_versions
from app.modules.catalogue.receiving import is_active_supplier
from app.modules.catalogue.versions import VersionContent
from app.modules.ingestion.fields import SuggestedField
from app.modules.ingestion.models import Draft, ProviderCache
from app.modules.ingestion.providers import (
    BarcodeProvider,
    LookupResult,
    enabled,
    fetch_result,
    result,
)
from app.modules.ingestion.suppliers import supplier_entries

GROUP_ORDER = {"GS1": 0, "OPEN": 1, "LICENSED": 2}


def barcode_identity(scheme: BarcodeScheme, raw: str) -> str:
    try:
        return normalize_barcode(scheme, raw)
    except ValueError as error:
        raise CommandProblem(422, "INVALID_BARCODE") from error


async def lock_identity(db: AsyncSession, scope: str, key: str) -> None:
    value = int.from_bytes(
        sha256(f"white-cloud:{scope}:{key}".encode()).digest()[:8], "big", signed=True
    )
    await db.execute(select(func.pg_advisory_xact_lock(cast(value, BigInteger))))


def snapshot_fields(snapshot: VersionContent) -> list[SuggestedField]:
    data = snapshot.model_dump(mode="json", exclude_none=True)
    label = data.pop("label", None)
    if label:
        data.update(label["declarations"])
        data["is_packaged_food"] = label["is_packaged_food"]
    return [
        SuggestedField(field=key, value=value)
        for key, value in data.items()
        if not isinstance(value, dict) or value.get("state") != "UNCAPTURED"
    ]


async def _cached(
    db: AsyncSession, store_id: UUID, provider: BarcodeProvider, scheme: str, code: str
):
    config = provider.config
    if not enabled(config):
        return await fetch_result(provider, scheme, code)
    # Include authorization-sensitive policy in the cache identity.
    scope = (
        str(store_id),
        config.name,
        config.group,
        str(config.endpoint),
        config.trusted,
        config.allow_raw_reference,
        config.ttl_seconds,
        scheme,
        code,
    )
    key = sha256(json.dumps(scope).encode()).hexdigest()
    await lock_identity(db, "provider", key)
    cached = await db.get(ProviderCache, key)
    now = datetime.now(UTC)
    if cached and cached.expires_at > now:
        return LookupResult.model_validate(cached.result)
    found = await fetch_result(provider, scheme, code)
    ttl = (
        config.ttl_seconds
        if found.status in ("MATCH", "NOT_FOUND")
        else min(config.ttl_seconds, 15)
    )
    values = {
        "result": found.model_dump(mode="json"),
        "expires_at": found.retrieved_at + timedelta(seconds=ttl),
    }
    await db.execute(
        insert(ProviderCache)
        .values(key=key, **values)
        .on_conflict_do_update(index_elements=[ProviderCache.key], set_=values)
    )
    return found


async def lookup_barcode(
    db: AsyncSession,
    store_id: UUID,
    scheme: BarcodeScheme,
    code: str,
    supplier_id: UUID | None,
    providers: list[BarcodeProvider],
) -> list[LookupResult]:
    sku_id, approved, pending = await intake_versions(db, store_id, scheme, code)
    if approved is not None:
        try:
            fields = snapshot_fields(await intake_snapshot(db, approved))
        except (ValidationError, CommandProblem):
            fields = []
        if fields:
            return [
                result(
                    "internal-catalogue",
                    "APPROVED",
                    "MATCH",
                    sku_id=sku_id,
                    version_id=approved.id,
                    fields=fields,
                    trusted=True,
                )
            ]
    results = []
    if pending is not None:
        try:
            fields = snapshot_fields(await intake_snapshot(db, pending))
        except (ValidationError, CommandProblem):
            fields = []
        results.append(
            result(
                "internal-catalogue",
                "PENDING",
                "MATCH",
                sku_id=sku_id,
                version_id=pending.id,
                fields=fields,
            )
        )
    draft_id = await db.scalar(
        select(Draft.id)
        .where(
            Draft.store_id == store_id,
            Draft.scheme == scheme,
            Draft.normalized_barcode == code,
            Draft.state.in_(("CAPTURE", "REVIEW", "CORRECTION")),
        )
        .order_by(Draft.updated_at.desc(), Draft.id)
        .limit(1)
    )
    if draft_id is not None:
        results.append(result("internal-drafts", "PENDING", "MATCH", draft_id=draft_id))

    if supplier_id is not None and await is_active_supplier(db, supplier_id):
        for row in await supplier_entries(db, store_id, supplier_id, scheme, code):
            try:
                fields = [
                    SuggestedField(field=field, value=value) for field, value in row.fields.items()
                ]
            except ValidationError:
                results.append(
                    result("supplier-feed", "SUPPLIER", "ERROR", error_code="INVALID_SUPPLIER_DATA")
                )
                continue
            if fields:
                results.append(
                    result(
                        "supplier-feed",
                        "SUPPLIER",
                        "MATCH",
                        fields=fields,
                        trusted=True,
                        source_reference=str(row.id),
                        supplier_id=supplier_id,
                    )
                )
    for provider in sorted(
        providers, key=lambda item: (GROUP_ORDER[item.config.group], item.config.name)
    ):
        results.append(await _cached(db, store_id, provider, scheme, code))
    return results
