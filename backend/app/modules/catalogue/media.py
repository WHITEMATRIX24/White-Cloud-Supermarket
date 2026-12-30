from asyncio import to_thread
from collections import OrderedDict
from dataclasses import dataclass
from datetime import UTC, datetime
from hashlib import sha256
from io import BytesIO
from typing import Literal
from uuid import UUID, uuid4

from botocore.exceptions import BotoCoreError, ClientError
from PIL import Image, ImageOps
from pydantic import BaseModel, ConfigDict
from sqlalchemy.ext.asyncio import AsyncSession

from app.core.problems import CommandProblem
from app.modules.audit.service import record_event
from app.modules.catalogue import packshot
from app.modules.catalogue.media_models import ProductMedia
from app.modules.catalogue.models import ProductVersion
from app.modules.catalogue.publication import checkout_offer
from app.modules.catalogue.versions import scoped_version
from app.modules.ingestion.evidence import _get_object, _private_put

MAX_PRODUCT_IMAGE_BYTES = 4 * 1024 * 1024


class MediaRef(BaseModel):
    model_config = ConfigDict(from_attributes=True)
    id: UUID
    version_id: UUID
    display_order: int
    alt_text: str
    width: int
    height: int


class MediaStatus(MediaRef):
    state: Literal["UPLOADED", "APPROVED", "PUBLISHED", "ARCHIVED"]


def gallery_items(
    version_id: UUID, components: list[UUID], rows: list[ProductMedia]
) -> list[MediaRef]:
    """Keep offer artwork first, then one published back per distinct product."""
    if not components:
        return [MediaRef.model_validate(row) for row in rows]

    own = []
    fallback = []
    backs = {}
    for row in rows:
        if row.version_id == version_id:
            own.append(row)
        # The catalogue importer marks the side in the image description.
        # Display order alone cannot distinguish a back from alternate artwork.
        elif row.alt_text.rstrip().casefold().endswith("(back)"):
            backs.setdefault(row.version_id, row)
        else:
            fallback.append(row)

    gallery = own or fallback
    seen = {row.checksum for row in gallery}
    for component in components:
        back = backs.get(component)
        if back and back.checksum not in seen:
            gallery.append(back)
            seen.add(back.checksum)
    return [
        MediaRef.model_validate(row).model_copy(update={"display_order": index})
        for index, row in enumerate(gallery)
    ]


@dataclass(frozen=True)
class ImageUpload:
    data: bytes
    media_type: str
    width: int
    height: int

    @property
    def checksum(self) -> str:
        return sha256(self.data).hexdigest()


def normalize_image(media_type: str, raw: bytes) -> ImageUpload:
    formats = {"image/jpeg": "JPEG", "image/png": "PNG", "image/webp": "WEBP"}
    if media_type not in formats:
        raise CommandProblem(422, "PRODUCT_MEDIA_FORMAT_UNSUPPORTED")
    if not raw or len(raw) > MAX_PRODUCT_IMAGE_BYTES:
        raise CommandProblem(413, "PRODUCT_MEDIA_SIZE_INVALID")
    try:
        with Image.open(BytesIO(raw), formats=[formats[media_type]]) as source:
            if source.width > 4096 or source.height > 4096 or getattr(source, "is_animated", False):
                raise ValueError("Unsupported image dimensions")
            oriented = ImageOps.exif_transpose(source)
            clean = Image.new("RGB", oriented.size, "white")
            pixels = oriented.convert("RGBA")
            clean.paste(pixels, mask=pixels.getchannel("A"))
            output = BytesIO()
            clean.save(output, format="WEBP", quality=88, method=4)
        data = output.getvalue()
    except (Image.DecompressionBombError, OSError, ValueError, SyntaxError):
        raise CommandProblem(422, "PRODUCT_MEDIA_INVALID_IMAGE") from None
    if len(data) > MAX_PRODUCT_IMAGE_BYTES:
        raise CommandProblem(413, "PRODUCT_MEDIA_SIZE_INVALID")
    return ImageUpload(data, "image/webp", clean.width, clean.height)


async def upload_media(
    db: AsyncSession,
    store: UUID,
    version: UUID,
    actor: UUID,
    key: UUID,
    alt: str,
    display_order: int,
    image: ImageUpload,
) -> MediaStatus:
    await scoped_version(db, store, version)
    identifier = uuid4()
    master = await to_thread(packshot.render, image.data, segment=True)
    digest = sha256(master).hexdigest()
    object_key = f"private/catalogue-media/{store}/{identifier}/source-v2-{digest}"
    try:
        await to_thread(_private_put, object_key, image.media_type, image.data)
        await to_thread(_private_put, object_key + ".studio", "image/webp", master)
    except (BotoCoreError, ClientError):
        raise CommandProblem(503, "PRODUCT_MEDIA_STORAGE_UNAVAILABLE") from None
    row = ProductMedia(
        id=identifier,
        store_id=store,
        version_id=version,
        uploaded_by=actor,
        object_key=object_key,
        checksum=image.checksum,
        display_order=display_order,
        alt_text=alt,
        width=image.width,
        height=image.height,
        size_bytes=len(image.data),
        content_type=image.media_type,
    )
    db.add(row)
    await db.flush()
    _event(db, row, actor, key, "upload")
    return MediaStatus.model_validate(row)


async def change_media(
    db: AsyncSession, store: UUID, identifier: UUID, actor: UUID, key: UUID, action: str
) -> MediaStatus:
    row = await db.get(ProductMedia, identifier, with_for_update=True)
    if row is None or row.store_id != store:
        raise CommandProblem(404, "PRODUCT_MEDIA_NOT_FOUND")
    if action == "approve":
        if row.state != "UPLOADED":
            raise CommandProblem(409, "PRODUCT_MEDIA_NOT_PENDING")
        row.approved_by = actor
        row.state = "APPROVED"
    elif action == "publish":
        if row.state == "PUBLISHED":
            return MediaStatus.model_validate(row)
        if row.state not in {"UPLOADED", "APPROVED"}:
            raise CommandProblem(409, "PRODUCT_MEDIA_NOT_PUBLISHABLE")
        try:
            await require_catalogue_media(db, row.store_id, row.version_id)
        except CommandProblem as error:
            if error.code == "PRODUCT_MEDIA_NOT_FOUND":
                raise CommandProblem(409, "PRODUCT_MEDIA_PRODUCT_NOT_ELIGIBLE") from error
            raise
        if row.state == "UPLOADED":
            row.approved_by = actor
        row.state = "PUBLISHED"
    elif action == "archive":
        if row.state not in {"UPLOADED", "APPROVED", "PUBLISHED"}:
            raise CommandProblem(409, "PRODUCT_MEDIA_NOT_ARCHIVABLE")
        row.state = "ARCHIVED"
    else:
        raise CommandProblem(422, "PRODUCT_MEDIA_ACTION_INVALID")
    _event(db, row, actor, key, action)
    return MediaStatus.model_validate(row)


async def require_catalogue_media(db: AsyncSession, store: UUID, version_id: UUID):
    version = await db.get(ProductVersion, version_id)
    offer = await checkout_offer(db, store, version.sku_id, datetime.now(UTC)) if version else None
    if offer is None or offer.version.id != version_id:
        raise CommandProblem(404, "PRODUCT_MEDIA_NOT_FOUND")
    return offer.item.component_version_ids


# Only encoded previews are cached. Each route still checks access before calling here.
_previews: OrderedDict[tuple[str, str, int], bytes] = OrderedDict()


async def packshot_bytes(media: ProductMedia, size: int) -> bytes:
    key = (media.object_key, media.checksum, size)
    if key in _previews:
        _previews.move_to_end(key)
        return _previews[key]
    result = await _render_packshot(media, size)
    if len(result) <= 256 * 1024:
        _previews[key] = result
        if len(_previews) > 96:
            _previews.popitem(last=False)
    return result


async def _render_packshot(media: ProductMedia, size: int) -> bytes:
    # Older listings keep their original artwork. Only trim white margins on request.
    key = media.object_key
    if "/source-" not in key:
        return await to_thread(packshot.render, await media_bytes(media), size=size)
    prefix = f"private/catalogue-media/{media.store_id}/{media.id}/source-"
    if not key.startswith(prefix):
        raise CommandProblem(503, "PRODUCT_MEDIA_INTEGRITY_ERROR")
    # Early studio images could isolate a logo and discard the surrounding package.
    # Rebuild those previews from the checksum-verified original on cache misses.
    if not key.startswith(prefix + "v2-"):
        return await to_thread(packshot.render, await media_bytes(media), size=size)
    try:
        master = await to_thread(_get_object, key + ".studio")
    except (BotoCoreError, ClientError):
        raise CommandProblem(503, "PRODUCT_MEDIA_STORAGE_UNAVAILABLE") from None
    if sha256(master).hexdigest() != key.removeprefix(prefix + "v2-"):
        raise CommandProblem(503, "PRODUCT_MEDIA_INTEGRITY_ERROR")
    return await to_thread(packshot.resize, master, size)


async def media_bytes(media: ProductMedia) -> bytes:
    if not media.object_key.startswith(f"private/catalogue-media/{media.store_id}/"):
        raise CommandProblem(503, "PRODUCT_MEDIA_INTEGRITY_ERROR")
    try:
        data = await to_thread(_get_object, media.object_key)
    except (BotoCoreError, ClientError):
        raise CommandProblem(503, "PRODUCT_MEDIA_STORAGE_UNAVAILABLE") from None
    if len(data) != media.size_bytes or sha256(data).hexdigest() != media.checksum:
        raise CommandProblem(503, "PRODUCT_MEDIA_INTEGRITY_ERROR")
    return data


def _event(db: AsyncSession, row: ProductMedia, actor: UUID, key: UUID, action: str) -> None:
    record_event(
        db,
        action=f"catalogue.media.{action}",
        outcome="SUCCESS",
        target_type="product_media",
        target_id=row.id,
        actor_user_id=actor,
        store_id=row.store_id,
        request_id=key,
        facts={"state": row.state},
    )
