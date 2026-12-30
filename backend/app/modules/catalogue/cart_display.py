"""Store-scoped display data for an owned basket, independent of stock eligibility."""
from asyncio import to_thread
from base64 import b64encode
from io import BytesIO
from uuid import UUID

from PIL import Image
from sqlalchemy import select

from app.core.problems import CommandProblem
from app.modules.catalogue.media import media_bytes
from app.modules.catalogue.media_models import ProductMedia
from app.modules.catalogue.models import ProductVersion
from app.modules.catalogue.publication import store_listing


async def cart_identity(db, store_id, sku_id, saved):
    if saved and saved.get("store_id") == str(store_id):
        return saved
    listing = await store_listing(db, store_id, sku_id)
    if not listing:
        return {}
    version = await db.get(ProductVersion, listing.product_version_id)
    if not version or version.sku_id != sku_id:
        return {}
    image = await db.scalar(
        select(ProductMedia.id)
        .where(
            ProductMedia.store_id == store_id,
            ProductMedia.version_id == version.id,
            ProductMedia.state == "PUBLISHED",
        )
        .order_by(ProductMedia.display_order, ProductMedia.id)
        .limit(1)
    )
    return {
        "store_id": str(store_id),
        "version_id": str(version.id),
        "name": version.name,
        "category_id": str(version.category_id) if version.category_id else None,
        "media_id": str(image) if image else None,
    }


def _thumbnail(data):
    with Image.open(BytesIO(data)) as image:
        image.thumbnail((192, 192), Image.Resampling.LANCZOS)
        output = BytesIO()
        image.save(output, format="WEBP", quality=88)
        return b64encode(output.getvalue()).decode("ascii")


async def cart_thumbnail(db, store_id, sku_id, saved):
    display = await cart_identity(db, store_id, sku_id, saved)
    if display.get("media_id"):
        row = await db.get(ProductMedia, UUID(display["media_id"]))
        if (
            row and row.store_id == store_id and row.state == "PUBLISHED"
            and str(row.version_id) == display["version_id"]
        ):
            return await to_thread(_thumbnail, await media_bytes(row))
    raise CommandProblem(404, "PRODUCT_MEDIA_NOT_FOUND")
