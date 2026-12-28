"""Local development only: sample imagery, never production image rights/identity verification."""

import asyncio
import html
import json
import re
from io import BytesIO
from pathlib import Path
from urllib.parse import quote
from uuid import UUID, uuid4

import httpx
from PIL import Image
from sqlalchemy import select

import app.main  # noqa: F401 - initialize application models before standalone checks
from app.db.session import SessionFactory
from app.modules.audit.service import record_event
from app.modules.catalogue.media import change_media, media_bytes, normalize_image, upload_media
from app.modules.catalogue.media_models import ProductMedia
from app.modules.catalogue.models import ProductVersion, Sku
from app.modules.catalogue.publication_models import StoreListing

MAKER = UUID("6df26e90-34a2-4a0c-9a90-edc64bf47fae")
CHECKER = UUID("79120796-0d1a-4d79-b1c5-479cf53e79b1")
MEAL = "https://www.themealdb.com/images/ingredients/"
DUMMY = "https://cdn.dummyjson.com/product-images/"
SOURCES = [
    "Apple",
    "Mango",
    "commons:Grapes bunch green.png",
    "Pomegranate",
    "Orange",
    "commons:Guava pink fruit.jpg",
    "Papaya",
    "commons:Watermelon seedless.jpg",
    "Pineapple",
    'commons:"Sweet lime of Salem".jpg',
    "Tomatoes",
    "Red Onions",
    "Potatoes",
    "Carrots",
    "Green Pepper",
    "Cucumber",
    "commons:Cauliflower (20240215).jpg",
    "Green Beans",
    "Beetroot",
    "Ginger",
    "Milk",
    "Butter",
    "Cheddar Cheese",
    "Yogurt",
    "Rice",
    "Flour",
    "Lentils",
    "Chickpeas",
    "Oats",
    "Honey",
    "Peanut Butter",
    "Coffee",
    "Orange Juice",
    "Almonds",
    "Cashew Nuts",
    "Raisins",
    "dummy:groceries/tissue-paper-box",
    "dummy:kitchen-accessories/bamboo-spatula",
    "dummy:skin-care/attitude-super-leaves-hand-soap",
    "dummy:skin-care/olay-ultra-moisture-shea-butter-body-wash",
]
FALLBACK = {
    34: "commons:Almonds.jpg",
    35: "commons:Cashew nuts.jpg",
    36: "commons:Raisins.jpg",
    6: "commons:Guava fruit with water.jpg",
}


def plain(s):
    return html.unescape(re.sub("<[^>]+>", "", s or "")).strip()


async def fetch(client, source):
    if source.startswith("commons:"):
        title = "File:" + source[8:]
        r = await client.get(
            "https://commons.wikimedia.org/w/api.php",
            params={
                "action": "query",
                "format": "json",
                "titles": title,
                "prop": "imageinfo",
                "iiprop": "url|extmetadata",
                "iiurlwidth": 700,
            },
        )
        r.raise_for_status()
        i = next(iter(r.json()["query"]["pages"].values()))["imageinfo"][0]
        m = i["extmetadata"]

        def get(k):
            return plain(m.get(k, {}).get("value", ""))

        lic = get("LicenseShortName")
        if not (lic.startswith("CC") or lic == "Public domain"):
            raise ValueError("unsupported licence " + lic)
        url = i.get("thumburl") or i["url"]
        credit = {
            "source": i["descriptionurl"],
            "author": get("Artist"),
            "license": lic,
            "license_url": get("LicenseUrl"),
            "changes": "Resized and converted to WebP; white background",
        }
    elif source.startswith("dummy:"):
        url = DUMMY + source[6:] + "/thumbnail.webp"
        credit = {
            "source": url,
            "author": "DummyJSON sample dataset",
            "license": "Local development sample only; production rights not verified",
        }
    else:
        url = MEAL + quote(source) + ".png"
        credit = {
            "source": url,
            "author": "TheMealDB",
            "license": "Free development use only; https://www.themealdb.com/terms_of_use.php",
        }
    r = await client.get(url)
    r.raise_for_status()
    with Image.open(BytesIO(r.content)) as im:
        im.load()
        im.thumbnail((850, 850))
        rgba = im.convert("RGBA")
        canvas = Image.new("RGB", (1000, 1000), "white")
        canvas.paste(
            rgba, ((1000 - rgba.width) // 2, (1000 - rgba.height) // 2), rgba.getchannel("A")
        )
        output = BytesIO()
        canvas.save(output, "WEBP", quality=90)
    return normalize_image("image/webp", output.getvalue()), credit


async def main():
    sem = asyncio.Semaphore(5)
    async with httpx.AsyncClient(
        timeout=15,
        follow_redirects=True,
        headers={"User-Agent": "WhiteCloudDemo/1.0 local development image fixtures"},
    ) as client:

        async def one(n, src):
            async with sem:
                for candidate in [src] + ([FALLBACK[n]] if n in FALLBACK else []):
                    try:
                        result = await fetch(client, candidate)
                        print("Downloaded", n, candidate, flush=True)
                        return n, result
                    except Exception as e:
                        print("Source failed", n, candidate, str(e)[:160], flush=True)
                return n, None

        images = dict(await asyncio.gather(*(one(n, src) for n, src in enumerate(SOURCES, 1))))
    credits = {}
    async with SessionFactory() as db:
        rows = (
            await db.execute(
                select(StoreListing, ProductVersion, Sku)
                .join(ProductVersion, ProductVersion.id == StoreListing.product_version_id)
                .join(Sku, Sku.id == StoreListing.sku_id)
                .where(Sku.sku_code.like("DEMO-20261211-%"), StoreListing.enabled.is_(True))
            )
        ).all()
    for listing, v, sku in rows:
        n = int(sku.sku_code.rsplit("-", 1)[1])
        if not images.get(n):
            continue
        image, credit = images[n]
        credits[sku.sku_code] = {"product": v.name, **credit}
        async with SessionFactory() as db:
            try:
                old = await db.scalar(
                    select(ProductMedia).where(
                        ProductMedia.store_id == listing.store_id,
                        ProductMedia.version_id == v.id,
                        ProductMedia.state == "PUBLISHED",
                    )
                )
                if old:
                    continue
                alt = (
                    v.name
                    + " - illustrative demo photo; "
                    + credit["author"]
                    + "; "
                    + credit["license"]
                )[:160]
                m = await upload_media(db, listing.store_id, v.id, MAKER, uuid4(), alt, 0, image)
                await change_media(db, listing.store_id, m.id, CHECKER, uuid4(), "approve")
                await change_media(db, listing.store_id, m.id, CHECKER, uuid4(), "publish")
                record_event(
                    db,
                    action="catalogue.media.demo_source",
                    outcome="SUCCESS",
                    target_type="product_media",
                    target_id=m.id,
                    actor_user_id=MAKER,
                    store_id=listing.store_id,
                    request_id=uuid4(),
                    facts=credit,
                )
                row = await db.get(ProductMedia, m.id)
                assert await media_bytes(row) == image.data
                await db.commit()
                print("Published", sku.sku_code, str(listing.store_id), flush=True)
            except Exception as e:
                await db.rollback()
                print("Publish failed", sku.sku_code, str(listing.store_id), str(e), flush=True)
    Path("/app/scripts/local_demo_image_credits.json").write_text(
        json.dumps(credits, indent=2, ensure_ascii=False), encoding="utf-8"
    )
    print("Completed; distinct sources", len(credits), flush=True)


asyncio.run(main())
