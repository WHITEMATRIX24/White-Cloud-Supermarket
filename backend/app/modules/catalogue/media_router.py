import re
from asyncio import gather, to_thread
from base64 import b64decode
from decimal import Decimal, InvalidOperation
from typing import Annotated, Literal
from uuid import UUID

from fastapi import APIRouter, File, Form, Response, UploadFile
from pydantic import Field
from sqlalchemy import select

from app.core.idempotency import commit_command
from app.core.problems import CommandProblem
from app.modules.audit.service import record_event
from app.modules.catalogue import (
    banners,
    combo_images,
    image_discovery,
    marketing_commons,
    marketing_web,
    media,
    smart_consumer,
)
from app.modules.catalogue.locks import lock_sku
from app.modules.catalogue.media_models import ProductMedia
from app.modules.catalogue.models import (
    ProductLabelVersion,
    ProductVersion,
    Sku,
    SkuBarcode,
    SkuComboComponent,
)
from app.modules.catalogue.router import WRITE_ERRORS, Actor, Db, RequestId, WorkflowRoute
from app.modules.catalogue.versions import scoped_version
from app.modules.identity.authorization import PermissionCode
from app.modules.ingestion.evidence import download
from app.modules.ingestion.evidence_models import EvidenceObject
from app.modules.ingestion.models import Draft, DraftEvidence
from app.modules.ingestion.providers import ProviderError, get_label_extractor
from app.modules.orders.carts import Body
from app.modules.orders.router import _staff

router = APIRouter(route_class=WorkflowRoute, tags=["product media"], responses=WRITE_ERRORS)


@router.get("/manager/stores/{store_id}/products/{version_id}/media")
async def review_media(
    store_id: UUID, version_id: UUID, db: Db, actor: Actor
) -> list[media.MediaStatus]:
    await _staff(db, actor, PermissionCode.PRODUCT_APPROVE, store_id)
    await scoped_version(db, store_id, version_id)
    rows = await db.scalars(
        select(ProductMedia)
        .where(ProductMedia.store_id == store_id, ProductMedia.version_id == version_id)
        .order_by(ProductMedia.display_order, ProductMedia.id)
        .limit(100)
    )
    return [media.MediaStatus.model_validate(row) for row in rows]


async def _image_scope(db: Db, store_id: UUID, version_id: UUID):
    version = await scoped_version(db, store_id, version_id)
    codes = list(
        await db.scalars(
            select(SkuBarcode.normalized_code)
            .where(
                SkuBarcode.sku_id == version.sku_id,
                SkuBarcode.scheme == "GTIN",
                SkuBarcode.retired_at.is_(None),
            )
            .order_by(SkuBarcode.normalized_code)
            .limit(3)
        )
    )
    label = await db.get(ProductLabelVersion, version.label_version_id)
    provider = "food" if label and label.is_packaged_food else "beauty"
    return version, codes, provider


async def _front_photos(db: Db, store_id: UUID, version_id: UUID):
    return list(
        await db.scalars(
            select(EvidenceObject)
            .join(DraftEvidence, DraftEvidence.evidence_id == EvidenceObject.id)
            .join(Draft, Draft.id == DraftEvidence.draft_id)
            .where(
                Draft.store_id == store_id,
                Draft.state == "SUBMITTED",
                Draft.submitted_version_id == version_id,
                EvidenceObject.store_id == store_id,
                EvidenceObject.category.in_(("FRONT", "PRODUCT_IMAGE")),
            )
            .distinct()
            .limit(8)
        )
    )


@router.get("/manager/stores/{store_id}/products/{version_id}/smart-consumer")
async def product_reference(
    store_id: UUID, version_id: UUID, db: Db, actor: Actor
) -> list[smart_consumer.Preview]:
    await _staff(db, actor, PermissionCode.PRODUCT_APPROVE, store_id)
    _, codes, _ = await _image_scope(db, store_id, version_id)
    results = await gather(*(smart_consumer.lookup(code) for code in codes))
    return [result for result in results if result]


@router.get("/staff/stores/{store_id}/smart-consumer/{gtin}")
async def receiver_reference(
    store_id: UUID, gtin: str, db: Db, actor: Actor
) -> smart_consumer.Preview | None:
    await _staff(db, actor, PermissionCode.INGESTION_EDIT, store_id)
    return await smart_consumer.lookup(gtin)


class SmartPhotoRequest(Body):
    gtin: str = Field(pattern=r"^[0-9]{14}$")
    photos: dict[
        Literal["front", "back"], Annotated[str, Field(pattern=r"^[0-9a-f]{64}$")]
    ] = Field(min_length=1, max_length=2)
    exact_match_confirmed: Literal[True]
    permission_confirmed: Literal[True]
    rights_reason: str = Field(min_length=10, max_length=500)
    publish: bool
    replace_id: UUID | None = None


class SmartPhotoResult(Body):
    images: list[media.MediaStatus]


@router.post("/manager/stores/{store_id}/products/{version_id}/smart-consumer")
async def save_smart_photos(
    store_id: UUID, version_id: UUID, db: Db, actor: Actor, key: RequestId, body: SmartPhotoRequest
) -> SmartPhotoResult:
    await _staff(db, actor, PermissionCode.INGESTION_EDIT, store_id)
    await _staff(db, actor, PermissionCode.PRODUCT_APPROVE, store_id)
    if body.publish:
        await _staff(db, actor, PermissionCode.STORE_PUBLISH, store_id)
    if body.replace_id and not body.publish:
        raise CommandProblem(422, "PRODUCT_IMAGE_REPLACE_REQUIRES_PUBLICATION")
    if len(body.rights_reason.strip()) < 10:
        raise CommandProblem(422, "PRODUCT_IMAGE_RIGHTS_REQUIRED")

    async def execute():
        version, codes, _ = await _image_scope(db, store_id, version_id)
        if body.gtin not in codes:
            raise CommandProblem(409, "PRODUCT_IMAGE_CHANGED")
        preview = await smart_consumer.lookup(body.gtin)
        images = {}
        for side in ("front", "back"):
            if side not in body.photos:
                continue
            if (
                not preview or preview.gtin != body.gtin
                or preview.digests.get(side) != body.photos[side]
            ):
                raise CommandProblem(409, "PRODUCT_IMAGE_CHANGED")
            raw = b64decode(preview.photos[side], validate=True)
            images[side] = await to_thread(media.normalize_image, "image/jpeg", raw)

        await lock_sku(db, version.sku_id)
        _, active, _ = await _image_scope(db, store_id, version_id)
        if body.gtin not in active:
            raise CommandProblem(409, "PRODUCT_IMAGE_CHANGED")
        rows = list(await db.scalars(
            select(ProductMedia).where(
                ProductMedia.store_id == store_id,
                ProductMedia.version_id == version_id,
                ProductMedia.state != "ARCHIVED",
            ).order_by(ProductMedia.display_order, ProductMedia.id).with_for_update()
        ))
        target = next((m for m in rows if m.id == body.replace_id and m.state == "PUBLISHED"), None)
        if body.replace_id and (
            not target or target.checksum in {i.checksum for i in images.values()}
        ):
            raise CommandProblem(409, "PRODUCT_IMAGE_REPLACEMENT_CHANGED")
        position = max((m.display_order for m in rows), default=-1) + 1
        saved = []
        for side, image in images.items():
            current = next((m for m in rows if m.checksum == image.checksum), None)
            order = target.display_order if target and not saved else position
            if current:
                if target and not saved:
                    current.display_order = order
                result = media.MediaStatus.model_validate(current)
            else:
                result = await media.upload_media(
                    db, store_id, version_id, actor.user_id, key,
                    f"{version.catalogue_name[:145]} ({side})", order, image
                )
            if body.publish:
                result = await media.change_media(
                    db, store_id, result.id, actor.user_id, key, "publish"
                )
            record_event(
                db, action="catalogue.media.marketing_import", outcome="SUCCESS",
                target_type="product_media", target_id=result.id, actor_user_id=actor.user_id,
                store_id=store_id, request_id=key, facts={
                    "source": "GS1 Smart Consumer", "reference": body.gtin, "side": side,
                    "rights_reason": body.rights_reason.strip(), "exact_match_confirmed": True,
                    "permission_confirmed": True, "checksum": image.checksum,
                    "replaces": str(target.id) if target and not saved else None,
                },
            )
            saved.append(result)
            position += 1
        if target:
            await media.change_media(db, store_id, target.id, actor.user_id, key, "archive")
        return SmartPhotoResult(images=saved)

    return await commit_command(
        db, actor.user_id, key, f"catalogue:gs1:{store_id}:{version_id}",
        body, SmartPhotoResult, execute,
    )


class MarketingDiscovery(image_discovery.DiscoveryResult):
    receiver_photos: list[UUID]
    web_search_enabled: bool
    registered_name: str
    registered_brand: str | None
    registered_quantity: str | None
    registered_variant: str | None


@router.get("/manager/stores/{store_id}/products/{version_id}/image-discovery")
async def discover_images(
    store_id: UUID, version_id: UUID, db: Db, actor: Actor, refresh: bool = False
) -> MarketingDiscovery:
    await _staff(db, actor, PermissionCode.PRODUCT_APPROVE, store_id)
    return await _discover_images(db, store_id, version_id, refresh=refresh)


async def _discover_images(db: Db, store_id: UUID, version_id: UUID, *, refresh: bool):
    version, codes, provider = await _image_scope(db, store_id, version_id)
    candidates, unavailable = [], []
    # Query the registered SKU's GTIN, never a client-provided URL or free-form query.
    primary = codes[0] if codes else ""
    sources = list(dict.fromkeys([provider, "products"])) if codes else []
    results = await gather(
        *(image_discovery.cached_discovery(source, primary, refresh=refresh) for source in sources),
        marketing_commons.cached_commons(
            marketing_commons.query_for(version), primary, refresh=refresh
        ),
        marketing_web.cached_web(
            marketing_web.query_for(version, primary), primary, refresh=refresh
        ),
        return_exceptions=True,
    )
    *barcode_results, commons, web = results
    for source, result in zip(sources, barcode_results, strict=True):
        found, failed = (None, True) if isinstance(result, Exception) else result
        if found:
            candidates.append(found[0])
        if failed:
            unavailable.append(image_discovery.SOURCES[source][0])
    commons_found, commons_failed = ([], True) if isinstance(commons, Exception) else commons
    candidates.extend(c for c, _ in commons_found)
    if commons_failed:
        unavailable.append("Wikimedia Commons")
    web_found, web_failed = ([], True) if isinstance(web, Exception) else web
    candidates.extend(c for c, _ in web_found)
    if web_failed:
        unavailable.append("Web image search")
    photos = await _front_photos(db, store_id, version_id)
    return MarketingDiscovery(
        candidates=candidates,
        unavailable=unavailable,
        receiver_photos=[p.id for p in photos],
        web_search_enabled=marketing_web.enabled(),
        registered_name=version.catalogue_name,
        registered_brand=version.catalogue_brand,
        registered_variant=version.catalogue_variant,
        registered_quantity=f"{version.net_quantity} {version.quantity_unit}"
        if version.net_quantity is not None
        else None,
    )


class ImageChoice(Body):
    provider: Literal["food", "beauty", "products", "commons", "receiver", "web"]
    barcode: str = Field(default="", max_length=14)
    token: str = Field(default="", max_length=64)
    evidence_id: UUID | None = None


async def _chosen_image(db: Db, store_id: UUID, version_id: UUID, choice: ImageChoice):
    version, codes, expected = await _image_scope(db, store_id, version_id)
    if choice.provider == "receiver":
        photos = await _front_photos(db, store_id, version_id)
        photo = next((p for p in photos if p.id == choice.evidence_id), None)
        if photo:
            return (
                version,
                image_discovery.square_packshot(photo.content_type, await download(photo)),
                "Receiver front photograph",
                str(photo.id),
            )
    elif (
        choice.provider == "web"
        and choice.barcode == (codes[0] if codes else "")
        and choice.evidence_id is None
    ):
        found = await marketing_web.web_image(
            marketing_web.query_for(version, choice.barcode), choice.barcode, choice.token
        )
        if found:
            candidate, image = found
            return version, image, candidate.source_url, choice.token
    elif (
        choice.provider == "commons"
        and choice.barcode == (codes[0] if codes else "")
        and choice.evidence_id is None
    ):
        found = await marketing_commons.commons_image(
            marketing_commons.query_for(version), choice.barcode, choice.token
        )
        if found:
            candidate, image = found
            return version, image, candidate.source_url, choice.token
    elif (
        choice.provider in (expected, "products")
        and choice.barcode in codes
        and choice.evidence_id is None
    ):
        found = await image_discovery.candidate_image(choice.provider, choice.barcode, choice.token)
        if found:
            candidate, image = found
            return version, image, candidate.source_url, choice.token
    raise CommandProblem(404, "PRODUCT_IMAGE_SUGGESTION_NOT_FOUND")


@router.get(
    "/manager/stores/{store_id}/products/{version_id}/image-discovery/preview",
    response_class=Response,
    responses={
        200: {"content": {"image/webp": {"schema": {"type": "string", "format": "binary"}}}}
    },
)
async def suggested_preview(
    store_id: UUID,
    version_id: UUID,
    db: Db,
    actor: Actor,
    provider: Literal["food", "beauty", "products", "commons", "receiver", "web"],
    barcode: str = "",
    token: str = "",
    evidence_id: UUID | None = None,
) -> Response:
    await _staff(db, actor, PermissionCode.PRODUCT_APPROVE, store_id)
    _, image, _, _ = await _chosen_image(
        db,
        store_id,
        version_id,
        ImageChoice(provider=provider, barcode=barcode, token=token, evidence_id=evidence_id),
    )
    return Response(
        image.data,
        media_type=image.media_type,
        headers={"Cache-Control": "private, no-store", "X-Content-Type-Options": "nosniff"},
    )


class ImageComparison(Body):
    status: Literal["REVIEW_REQUIRED", "UNAVAILABLE"]
    observed: dict[str, str]
    checks: dict[str, Literal["MATCH", "DIFFERENT", "UNREADABLE"]]


def identity_checks(version, observed: dict[str, str]):
    def canonical(value):
        return re.sub(r"[^a-z0-9]", "", str(value).lower())

    checks = {}
    for field in ("name", "brand", "variant", "net_quantity", "quantity_unit"):
        expected = getattr(version, field)
        if expected is None:
            continue
        actual = observed.get(field)
        if not actual:
            checks[field] = "UNREADABLE"
        else:
            if field == "net_quantity":
                try:
                    same = Decimal(str(expected)) == Decimal(actual)
                except InvalidOperation:
                    same = False
            else:
                same = canonical(expected) == canonical(actual)
            checks[field] = "MATCH" if same else "DIFFERENT"
    return checks


@router.post("/manager/stores/{store_id}/products/{version_id}/image-discovery/compare")
async def compare_image(
    store_id: UUID, version_id: UUID, db: Db, actor: Actor, key: RequestId, body: ImageChoice
) -> ImageComparison:
    await _staff(db, actor, PermissionCode.PRODUCT_APPROVE, store_id)
    version, image, _, _ = await _chosen_image(db, store_id, version_id, body)
    extractor = get_label_extractor()
    if extractor is None:
        return ImageComparison(status="UNAVAILABLE", observed={}, checks={})
    try:
        fields = await extractor.extract(image.data, image.media_type)
    except (ProviderError, TimeoutError):
        return ImageComparison(status="UNAVAILABLE", observed={}, checks={})
    observed = {
        f.field: str(f.value)[:200]
        for f in fields
        if f.field in {"name", "brand", "variant", "net_quantity", "quantity_unit"}
    }
    return ImageComparison(
        status="REVIEW_REQUIRED", observed=observed, checks=identity_checks(version, observed)
    )


class ImportMarketingImage(ImageChoice):
    exact_match_confirmed: Literal[True]
    rights_reason: str = Field(min_length=10, max_length=500)
    expected_checksum: str = Field(pattern=r"^[a-f0-9]{64}$")


@router.post(
    "/manager/stores/{store_id}/products/{version_id}/image-discovery/import", status_code=201
)
async def import_marketing_image(
    store_id: UUID,
    version_id: UUID,
    db: Db,
    actor: Actor,
    key: RequestId,
    body: ImportMarketingImage,
) -> media.MediaStatus:
    await _staff(db, actor, PermissionCode.INGESTION_EDIT, store_id)

    async def execute():
        version, image, source, reference = await _chosen_image(db, store_id, version_id, body)
        if image.checksum != body.expected_checksum:
            raise CommandProblem(409, "PRODUCT_IMAGE_CHANGED")
        if len(body.rights_reason.strip()) < 10:
            raise CommandProblem(422, "PRODUCT_IMAGE_RIGHTS_REQUIRED")
        await lock_sku(db, version.sku_id)
        await scoped_version(db, store_id, version_id)
        existing = await db.scalar(
            select(ProductMedia)
            .where(
                ProductMedia.store_id == store_id,
                ProductMedia.version_id == version_id,
                ProductMedia.checksum == image.checksum,
                ProductMedia.state != "ARCHIVED",
            )
            .limit(1)
        )
        if existing:
            return media.MediaStatus.model_validate(existing)
        result = await media.upload_media(
            db, store_id, version_id, actor.user_id, key, version.catalogue_name[:160], 0, image
        )
        record_event(
            db,
            action="catalogue.media.marketing_import",
            outcome="SUCCESS",
            target_type="product_media",
            target_id=result.id,
            actor_user_id=actor.user_id,
            store_id=store_id,
            request_id=key,
            facts={
                "source": source,
                "reference": reference,
                "rights_reason": body.rights_reason.strip(),
                "exact_match_confirmed": True,
                "checksum": image.checksum,
            },
        )
        return result

    return await commit_command(
        db,
        actor.user_id,
        key,
        f"catalogue:marketing-image:{store_id}:{version_id}",
        body,
        media.MediaStatus,
        execute,
    )


@router.get(
    "/manager/stores/{store_id}/media/{media_id}/preview",
    response_class=Response,
    responses={
        200: {"content": {"image/webp": {"schema": {"type": "string", "format": "binary"}}}}
    },
)
async def private_media_preview(
    store_id: UUID, media_id: UUID, db: Db, actor: Actor,
    preset: Literal["original", "studio"] = "original",
) -> Response:
    await _staff(db, actor, PermissionCode.PRODUCT_APPROVE, store_id)
    row = await db.get(ProductMedia, media_id)
    if row is None or row.store_id != store_id:
        raise CommandProblem(404, "PRODUCT_MEDIA_NOT_FOUND")
    await scoped_version(db, store_id, row.version_id)
    return Response(
        await media.packshot_bytes(row, 600)
        if preset == "studio"
        else await media.media_bytes(row),
        media_type=row.content_type,
        headers={"Cache-Control": "private, no-store", "X-Content-Type-Options": "nosniff"},
    )


class ComboSource(Body):
    id: UUID
    version_id: UUID
    name: str
    brand: str | None
    quantity: str | None
    state: Literal["APPROVED", "PUBLISHED"]


@router.get("/manager/stores/{store_id}/combo-images/sources")
async def combo_sources(store_id: UUID, db: Db, actor: Actor, q: str = "") -> list[ComboSource]:
    await _staff(db, actor, PermissionCode.PRODUCT_APPROVE, store_id)
    if len(q) > 120:
        raise CommandProblem(422, "COMBO_SEARCH_TOO_LONG")
    statement = (
        select(ProductMedia, ProductVersion)
        .join(ProductVersion, ProductVersion.id == ProductMedia.version_id)
        .where(ProductMedia.store_id == store_id, ProductMedia.state.in_(("APPROVED", "PUBLISHED")))
    )
    if q.startswith("sku:"):
        statement = statement.join(Sku, Sku.id == ProductVersion.sku_id).where(
            Sku.sku_code == q[4:]
        )
    elif q.strip():
        statement = statement.where(ProductVersion.name.icontains(q.strip(), autoescape=True))
    rows = (
        await db.execute(
            statement.order_by(
                ProductVersion.name, ProductMedia.display_order, ProductMedia.id
            ).limit(100)
        )
    ).all()
    result = []
    for row, version in rows:
        try:
            await scoped_version(db, store_id, version.id)
        except CommandProblem:
            continue
        result.append(
            ComboSource(
                id=row.id,
                version_id=version.id,
                name=version.catalogue_name,
                brand=version.catalogue_brand,
                quantity=f"{version.net_quantity} {version.quantity_unit}"
                if version.net_quantity is not None
                else None,
                state=row.state,
            )
        )
    return result


class ComboImageRequest(Body):
    version_id: UUID | None = None
    media_ids: list[UUID] = Field(min_length=2, max_length=6)
    layout: Literal["auto", "row", "grid"] = "auto"
    composition_rights_confirmed: Literal[True]


@router.post(
    "/manager/stores/{store_id}/combo-images/render",
    response_class=Response,
    responses={
        200: {"content": {"image/webp": {"schema": {"type": "string", "format": "binary"}}}}
    },
)
async def render_combo(
    store_id: UUID, db: Db, actor: Actor, key: RequestId, body: ComboImageRequest
) -> Response:
    await _staff(db, actor, PermissionCode.PRODUCT_APPROVE, store_id)
    images = {}
    source_skus = {}
    for identifier in dict.fromkeys(body.media_ids):
        row = await db.get(ProductMedia, identifier)
        if row is None or row.store_id != store_id or row.state not in {"APPROVED", "PUBLISHED"}:
            raise CommandProblem(404, "COMBO_APPROVED_IMAGE_REQUIRED")
        source_skus[identifier] = (await scoped_version(db, store_id, row.version_id)).sku_id
        images[identifier] = await media.media_bytes(row)
    from asyncio import to_thread

    free = 0
    if body.version_id:
        from collections import Counter

        target = await scoped_version(db, store_id, body.version_id)
        sku = await db.get(Sku, target.sku_id)
        parts = list(
            await db.scalars(
                select(SkuComboComponent).where(SkuComboComponent.combo_sku_id == target.sku_id)
            )
        )
        if parts and Counter(source_skus[i] for i in body.media_ids) != {
            p.component_sku_id: p.quantity for p in parts
        }:
            raise CommandProblem(409, "COMBO_RECIPE_CHANGED")
        if sku.product_type == "PROMOTIONAL_COMBO":
            if len(parts) != 1 or not 0 < parts[0].free_quantity < parts[0].quantity:
                raise CommandProblem(409, "COMBO_RECIPE_CHANGED")
            free = parts[0].free_quantity
    output = await to_thread(
        combo_images.compose, [images[i] for i in body.media_ids], body.layout, free
    )
    return Response(
        output,
        media_type="image/webp",
        headers={
            "Cache-Control": "private, no-store",
            "X-Content-Type-Options": "nosniff",
            "Content-Disposition": "attachment; filename=white-cloud-combo.webp",
        },
    )


class MediaUploadClaim(Body):
    display_order: int
    alt_text: str
    checksum: str


class StateChange(Body):
    action: Literal["approve", "publish", "archive"]


@router.post("/manager/stores/{store_id}/products/{version_id}/media", status_code=201)
async def upload(
    store_id: UUID,
    version_id: UUID,
    key: RequestId,
    db: Db,
    actor: Actor,
    file: Annotated[UploadFile, File()],
    alt_text: Annotated[str, Form(min_length=1, max_length=160)],
    display_order: Annotated[int, Form(ge=0, le=1000)] = 0,
) -> media.MediaStatus:
    await _staff(db, actor, PermissionCode.INGESTION_EDIT, store_id)
    try:
        raw = await file.read(media.MAX_PRODUCT_IMAGE_BYTES + 1)
        image = await to_thread(media.normalize_image, file.content_type or "", raw)
    finally:
        await file.close()
    claim = MediaUploadClaim(
        display_order=display_order, alt_text=alt_text, checksum=image.checksum
    )
    return await commit_command(
        db,
        actor.user_id,
        key,
        f"catalogue:media:{store_id}:{version_id}:upload",
        claim,
        media.MediaStatus,
        lambda: media.upload_media(
            db, store_id, version_id, actor.user_id, key, alt_text, display_order, image
        ),
    )


@router.post("/manager/stores/{store_id}/media/{media_id}/state")
async def state(
    store_id: UUID,
    media_id: UUID,
    body: StateChange,
    key: RequestId,
    db: Db,
    actor: Actor,
) -> media.MediaStatus:
    permission = (
        PermissionCode.PRODUCT_APPROVE if body.action == "approve" else PermissionCode.STORE_PUBLISH
    )
    await _staff(db, actor, permission, store_id)
    if body.action == "publish":
        await _staff(db, actor, PermissionCode.PRODUCT_APPROVE, store_id)
    return await commit_command(
        db,
        actor.user_id,
        key,
        f"catalogue:media:{media_id}:{body.action}",
        body,
        media.MediaStatus,
        lambda: media.change_media(db, store_id, media_id, actor.user_id, key, body.action),
    )


@router.get("/catalogue/product-media/{version_id}/items")
async def product_media(version_id: UUID, store_id: UUID, db: Db) -> list[media.MediaRef]:
    components = await media.require_catalogue_media(db, store_id, version_id)
    rows = list(await db.scalars(
        select(ProductMedia)
        .where(
            ProductMedia.store_id == store_id,
            ProductMedia.version_id.in_([version_id, *components]),
            ProductMedia.state == "PUBLISHED",
        )
        .order_by(ProductMedia.display_order, ProductMedia.id)
    ))
    return media.gallery_items(version_id, components, rows)


@router.get(
    "/catalogue/media/{media_id}",
    response_class=Response,
    responses={
        200: {"content": {"image/webp": {"schema": {"type": "string", "format": "binary"}}}}
    },
)
async def public_asset(
    media_id: UUID, store_id: UUID, db: Db, size: Literal["200", "400", "600", "1200"] | None = None
) -> Response:
    row = await db.get(ProductMedia, media_id)
    if row is None or row.store_id != store_id or row.state != "PUBLISHED":
        raise CommandProblem(404, "PRODUCT_MEDIA_NOT_FOUND")
    await media.require_catalogue_media(db, store_id, row.version_id)
    return Response(
        await media.packshot_bytes(row, int(size)) if size else await media.media_bytes(row),
        media_type=row.content_type,
        headers={"Cache-Control": "no-store", "X-Content-Type-Options": "nosniff"},
    )


banners.register(router)
