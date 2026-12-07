from typing import Annotated, Literal
from uuid import UUID

from fastapi import APIRouter, File, Form, Response, UploadFile
from sqlalchemy import select

from app.core.idempotency import commit_command
from app.core.problems import CommandProblem
from app.modules.catalogue import media
from app.modules.catalogue.media_models import ProductMedia
from app.modules.catalogue.router import WRITE_ERRORS, Actor, Db, RequestId, WorkflowRoute
from app.modules.catalogue.versions import scoped_version
from app.modules.identity.authorization import PermissionCode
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
        image = media.normalize_image(file.content_type or "", raw)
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
    await media.require_catalogue_media(db, store_id, version_id)
    rows = await db.scalars(
        select(ProductMedia)
        .where(
            ProductMedia.store_id == store_id,
            ProductMedia.version_id == version_id,
            ProductMedia.state == "PUBLISHED",
        )
        .order_by(ProductMedia.display_order, ProductMedia.id)
    )
    return [media.MediaRef.model_validate(row) for row in rows]


@router.get(
    "/catalogue/media/{media_id}",
    response_class=Response,
    responses={
        200: {"content": {"image/webp": {"schema": {"type": "string", "format": "binary"}}}}
    },
)
async def public_asset(media_id: UUID, store_id: UUID, db: Db) -> Response:
    row = await db.get(ProductMedia, media_id)
    if row is None or row.store_id != store_id or row.state != "PUBLISHED":
        raise CommandProblem(404, "PRODUCT_MEDIA_NOT_FOUND")
    await media.require_catalogue_media(db, store_id, row.version_id)
    return Response(
        await media.media_bytes(row),
        media_type=row.content_type,
        headers={"Cache-Control": "no-store", "X-Content-Type-Options": "nosniff"},
    )
