"""Generate local demo home artwork from approved demo product photos."""

import asyncio
from io import BytesIO
from pathlib import Path

from PIL import Image, ImageDraw, ImageFilter, ImageOps
from sqlalchemy import select

import app.main  # noqa: F401 - initialize application models before standalone checks
from app.db.session import SessionFactory
from app.modules.catalogue.media import media_bytes
from app.modules.catalogue.media_models import ProductMedia
from app.modules.catalogue.models import ProductVersion, Sku

OUT = Path("/tmp/wc-home-art")
OUT.mkdir(exist_ok=True)


def cut(im):
    im = im.convert("RGBA")
    im.thumbnail((440, 440))
    # Only remove white connected to outer boundary; preserve white inside milk and soap.
    rgb = im.convert("RGB")
    mask = Image.new("L", im.size, 0)
    mask.putdata([255 if min(px) > 236 and max(px) - min(px) < 23 else 0 for px in rgb.getdata()])
    pad = Image.new("L", (im.width + 2, im.height + 2), 255)
    pad.paste(mask, (1, 1))
    ImageDraw.floodfill(pad, (0, 0), 128)
    bg = pad.crop((1, 1, im.width + 1, im.height + 1))
    a = bg.point(lambda v: 0 if v == 128 else 255)
    im.putalpha(a.filter(ImageFilter.GaussianBlur(0.55)))
    return im.crop(im.getbbox()) if im.getbbox() else im


def paste(canvas, img, x, y, w, h, angle=0):
    obj = ImageOps.contain(img, (w, h))
    if angle:
        obj = obj.rotate(angle, Image.Resampling.BICUBIC, expand=True)
    xx = int(x - obj.width / 2)
    yy = int(y - obj.height / 2)
    shadow = Image.new("RGBA", canvas.size)
    sh = Image.new("RGBA", obj.size, (28, 18, 68, 0))
    sh.putalpha(obj.getchannel("A").point(lambda x: int(x * 0.26)))
    shadow.paste(sh, (xx, yy + 9), sh)
    canvas.alpha_composite(shadow.filter(ImageFilter.GaussianBlur(9)))
    canvas.alpha_composite(obj, (xx, yy))


async def main():
    pictures = {}
    async with SessionFactory() as db:
        rows = (
            await db.execute(
                select(Sku.sku_code, ProductMedia)
                .join(ProductVersion, ProductVersion.sku_id == Sku.id)
                .join(ProductMedia, ProductMedia.version_id == ProductVersion.id)
                .where(Sku.sku_code.like("DEMO-20261211-%"), ProductMedia.state == "PUBLISHED")
            )
        ).all()
        for code, media in rows:
            n = int(code.rsplit("-", 1)[1])
            if n not in pictures:
                pictures[n] = cut(Image.open(BytesIO(await media_bytes(media))))
    groups = {
        "produce": [11, 14, 1],
        "dairy": [21, 23, 22],
        "pantry": [25, 27, 28],
        "snacks": [34, 35, 36],
        "drinks": [30, 33, 32],
        "personal": [39, 40],
        "home": [37, 38],
        "breakfast": [29, 21, 2],
        "harvest": [11, 14, 15],
    }
    for name, ids in groups.items():
        canvas = Image.new("RGBA", (520, 330))
        positions = (
            [(158, 178, 220, 245, 10), (350, 174, 230, 245, -9), (260, 232, 230, 170, 0)]
            if len(ids) == 3
            else [(185, 180, 220, 265, 8), (338, 175, 220, 260, -9)]
        )
        for i, pos in zip(ids, positions, strict=False):
            if i in pictures:
                paste(canvas, pictures[i], *pos)
        canvas.save(OUT / f"aurora-{name}.webp", quality=90, method=6)
    print("Created", len(groups), "category artworks")


asyncio.run(main())
