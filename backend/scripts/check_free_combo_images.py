import asyncio
from io import BytesIO
from uuid import uuid4

from PIL import Image
from sqlalchemy import select

from app.core.problems import CommandProblem
from app.db.session import SessionFactory, engine
from app.modules.catalogue import image_discovery as discovery
from app.modules.catalogue import marketing_commons as commons
from app.modules.catalogue.media_models import ProductMedia
from app.modules.catalogue.media_router import ComboImageRequest, combo_sources, render_combo
from app.modules.identity.authorization import ActorContext
from app.modules.identity.models import UserRole

barcode = "03017620422003"
url = "https://images.openproductsfacts.org/images/products/301/762/042/2003/front_en.1.400.jpg"
assert discovery.valid_image_url("products", barcode, url)
assert not discovery.valid_image_url(
    "products", barcode, url.replace("images.openproductsfacts.org", "127.0.0.1")
)
info = {
    "mime": "image/jpeg",
    "thumburl": "https://upload.wikimedia.org/wikipedia/commons/thumb/a/ab/Test.jpg/600px-Test.jpg",
    "extmetadata": {
        "LicenseShortName": {"value": "CC0"},
        "AttributionRequired": {"value": "false"},
    },
}
payload = {"query": {"pages": [{"title": "File:Test.jpg", "imageinfo": [info]}]}}
assert len(commons.parse_results(payload, barcode)) == 1
info["extmetadata"]["AttributionRequired"]["value"] = "true"
assert not commons.parse_results(payload, barcode)
info["extmetadata"]["AttributionRequired"]["value"] = "false"
info["thumburl"] = "https://127.0.0.1/secret"
assert not commons.parse_results(payload, barcode)
print("PASS: free provider URL scope and Commons license filters", flush=True)


async def main():
    results = await asyncio.gather(
        discovery.cached_discovery("products", barcode, refresh=True),
        commons.cached_commons("Nutella", barcode, refresh=True),
    )
    print(
        "Open Products Facts live request:",
        "unavailable" if results[0][1] else "match" if results[0][0] else "no matching image",
        flush=True,
    )
    print(
        "Commons live request:",
        "unavailable" if results[1][1] else str(len(results[1][0])) + " eligible suggestions",
        flush=True,
    )
    async with SessionFactory() as db:
        row = await db.scalar(
            select(ProductMedia).where(ProductMedia.state.in_(("APPROVED", "PUBLISHED"))).limit(1)
        )
        if row:
            manager = await db.scalar(
                select(UserRole.user_id)
                .where(
                    UserRole.store_id == row.store_id,
                    UserRole.role_code == "MANAGER",
                    UserRole.revoked_at.is_(None),
                )
                .limit(1)
            )
            if manager:
                actor = ActorContext(manager, True)
                sources = await combo_sources(row.store_id, db, actor)
                print("Approved images available:", len(sources), flush=True)
                if sources:
                    ids = [s.id for s in sources[:2]]
                    if len(ids) == 1:
                        ids.append(ids[0])
                    response = await render_combo(
                        row.store_id,
                        db,
                        actor,
                        uuid4(),
                        ComboImageRequest(media_ids=ids, composition_rights_confirmed=True),
                    )
                    with Image.open(BytesIO(response.body)) as pic:
                        assert pic.size == (1000, 1000) and pic.format == "WEBP"
                    print("PASS: actual stored approved images composed", flush=True)
                    try:
                        await render_combo(
                            row.store_id,
                            db,
                            actor,
                            uuid4(),
                            ComboImageRequest(
                                media_ids=[ids[0], uuid4()], composition_rights_confirmed=True
                            ),
                        )
                    except CommandProblem:
                        print("PASS: invalid source rejected", flush=True)
                    else:
                        raise AssertionError("Invalid source accepted")
            else:
                print("No manager fixture for store", flush=True)
        else:
            print(
                "No approved media fixture; render endpoint cannot be tested with existing rows",
                flush=True,
            )
    await engine.dispose()


asyncio.run(main())
