"""Local demo images only. Never replace an existing catalogue image."""

import asyncio
from uuid import UUID, uuid4

from sqlalchemy import select

import app.main  # noqa: F401 - initialize application models before standalone checks
from app.core.config import settings
from app.db.session import SessionFactory
from app.modules.catalogue import media
from app.modules.catalogue.media_models import ProductMedia
from app.modules.catalogue.media_router import ComboImageRequest, combo_sources, render_combo
from app.modules.catalogue.models import ProductVersion, Sku
from app.modules.identity.authorization import ActorContext

STORE = UUID("51f0b227-f868-465d-9ad5-6782bea264ef")
ACTOR = ActorContext(UUID("79120796-0d1a-4d79-b1c5-479cf53e79b1"), True)


async def main():
    if settings.app_env != "local":
        raise RuntimeError("Local demo only")
    async with SessionFactory() as db:

        async def source(code):
            rows = await combo_sources(STORE, db, ACTOR, "sku:" + code)
            if not rows:
                raise ValueError(code)
            return rows[0].id

        apple, orange, guava = [await source("DEMO-20261211-" + i) for i in ("1", "5", "6")]
        single = None
        for i in range(1, 6):
            version = (
                await db.scalars(
                    select(ProductVersion)
                    .join(Sku)
                    .where(
                        Sku.sku_code == f"DEMO-COMBO-{i}",
                        ProductVersion.brand == "White Cloud Demo",
                    )
                )
            ).one()
            if i == 1:
                data = await media.media_bytes(await db.get(ProductMedia, apple))
            else:
                ids = {
                    2: [single] * 2,
                    3: [apple, orange, guava],
                    4: [single] * 3,
                    5: [apple] * 2 + [orange] * 2,
                }[i]
                response = await render_combo(
                    STORE,
                    db,
                    ACTOR,
                    uuid4(),
                    ComboImageRequest(
                        version_id=version.id,
                        media_ids=ids,
                        composition_rights_confirmed=True,
                        layout="grid" if i == 5 else "auto",
                    ),
                )
                data = response.body
            image = media.normalize_image("image/webp", data)
            assert image.width == image.height == 1000
            existing = await db.scalar(
                select(ProductMedia).where(
                    ProductMedia.store_id == STORE,
                    ProductMedia.version_id == version.id,
                    ProductMedia.state != "ARCHIVED",
                )
            )
            if not existing:
                alt = (
                    version.catalogue_name
                    + " - local demo only, TheMealDB"
                    + (", Guava by Ivar Leidus, CC BY-SA 4.0, adapted" if i == 3 else "")
                )
                result = await media.upload_media(
                    db, STORE, version.id, ACTOR.user_id, uuid4(), alt, 0, image
                )
                await db.flush()
                await media.change_media(db, STORE, result.id, ACTOR.user_id, uuid4(), "approve")
                await db.flush()
                await media.change_media(db, STORE, result.id, ACTOR.user_id, uuid4(), "publish")
                await db.flush()
            if i == 1:
                single = await source("DEMO-COMBO-1")
            print(version.name, len(data), "existing" if existing else "published")
        await db.commit()


if __name__ == "__main__":
    asyncio.run(main())
