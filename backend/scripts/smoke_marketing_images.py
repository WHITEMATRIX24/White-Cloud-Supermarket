import asyncio

from sqlalchemy import select

from app.db.session import SessionFactory, engine
from app.modules.catalogue.image_discovery import cached_discovery, candidate_image
from app.modules.catalogue.media_router import discover_images, review_media
from app.modules.identity.authorization import ActorContext
from app.modules.identity.models import UserRole
from app.modules.ingestion.models import Draft
from app.modules.ingestion.providers import ProviderError, get_label_extractor


async def main():
    async with SessionFactory() as db:
        draft = await db.scalar(
            select(Draft)
            .where(Draft.state == "SUBMITTED", Draft.submitted_version_id.is_not(None))
            .limit(1)
        )
        if draft:
            manager = await db.scalar(
                select(UserRole.user_id)
                .where(
                    UserRole.store_id == draft.store_id,
                    UserRole.role_code == "MANAGER",
                    UserRole.revoked_at.is_(None),
                )
                .limit(1)
            )
            if manager:
                result = await discover_images(
                    draft.store_id, draft.submitted_version_id, db, ActorContext(manager, True)
                )
                print(
                    "Scoped review:",
                    result.registered_name,
                    "internet candidates:",
                    len(result.candidates),
                    "private front photos:",
                    len(result.receiver_photos),
                    "unavailable sources:",
                    result.unavailable,
                    flush=True,
                )
                print(
                    "Saved media count:",
                    len(
                        await review_media(
                            draft.store_id,
                            draft.submitted_version_id,
                            db,
                            ActorContext(manager, True),
                        )
                    ),
                    flush=True,
                )
            else:
                print("No scoped manager fixture", flush=True)
        else:
            print("No submitted dummy product", flush=True)
    found, failed = await cached_discovery("food", "3017620422003")
    if found:
        image = await candidate_image("food", "3017620422003", found[0].token)
        # candidate_image checks exact URL and cached barcode; only use public sample.
        extractor = get_label_extractor()
        if image and extractor:
            try:
                fields = await extractor.extract(image[1].data, image[1].media_type)
                print("Gemini image check:", len(fields), "fields", flush=True)
                print(
                    "Readable identity:",
                    {
                        f.field: str(f.value)[:80]
                        for f in fields
                        if f.field in {"name", "brand", "net_quantity", "quantity_unit"}
                    },
                    flush=True,
                )
            except ProviderError:
                print("Gemini image check unavailable", flush=True)
    await engine.dispose()


asyncio.run(main())
