"""Read up to 100 distinct GTINs from stdin and print a private HTML review page.

Run python -m scripts.review_smart_consumer from the backend directory.
One barcode per line. No database writes or publication permissions are granted.
"""

import asyncio
import sys
from html import escape

from app.modules.catalogue.barcodes import BarcodeScheme, normalize_barcode
from app.modules.catalogue.smart_consumer import lookup


def codes(lines):
    unique = {}
    for number, line in enumerate(lines, 1):
        if not line.strip():
            continue
        try:
            code = normalize_barcode(BarcodeScheme.GTIN, line)
            if not code.strip("0"):
                raise ValueError
        except ValueError:
            raise ValueError(f"Invalid GTIN on line {number}") from None
        unique[code] = None
        if len(unique) > 100:
            raise ValueError("Split the list into batches of 100 distinct GTINs")
    if not unique:
        raise ValueError("No barcodes supplied")
    return list(unique)


async def review(lines):
    batch = codes(lines)
    yield """<!doctype html><html lang="en"><meta charset="utf-8">
    <meta name="viewport" content="width=device-width,initial-scale=1">
    <title>White Cloud | GS1 review</title>
    <style>body{font:16px/1.5 system-ui;color:#271747;background:#f6f3ff;
    max-width:920px;margin:auto;padding:4vw}article{background:white;
    border-radius:18px;padding:22px;margin:18px 0;overflow-wrap:anywhere}
    a,h1{color:#6932b8}figure{display:inline-block;width:45%;margin:2%}
    img{width:100%;height:300px;object-fit:contain}figcaption{font-weight:bold}
    </style><h1>White Cloud &middot; GS1 review</h1>
    <p>Private previews from Smart Consumer. Check the physical pack and image
    permissions before use. Prices, stock and expiry require receiving checks.</p>"""
    for code in batch:
        item = await lookup(code)
        yield f'<article><a href="https://smartconsumer.org.in/01/{code}">{code}</a>'
        if not item or item.gtin != code:
            yield "<h2>No verified match returned</h2></article>"
            continue
        yield f"<h2>{escape(item.name)}</h2>"
        for field in ("brand", "manufacturer", "country", "category", "description"):
            value = getattr(item, field)
            if value:
                yield f"<div><b>{field.title()}</b> &middot; {escape(value)}</div>"
        for side in ("front", "back"):
            image = item.photos.get(side)
            yield f"<figure><figcaption>{side.title()}</figcaption>"
            if image:
                yield f'<img alt="{side}" src="data:image/jpeg;base64,{escape(image)}">'
            elif item.photo_status.get(side) == "duplicate":
                yield "<p>Same image as the front</p>"
            elif item.photo_status.get(side) == "failed":
                yield "<p>Photo failed to load. Retry the lookup.</p>"
            elif item.photo_status.get(side) == "missing":
                yield "<p>No matching photo link on the GS1 page</p>"
            else:
                yield "<p>No preview returned</p>"
            yield "</figure>"
        yield "</article>"
    yield "</html>"


async def main():
    async for chunk in review(sys.stdin):
        print(chunk)


if __name__ == "__main__":
    try:
        asyncio.run(main())
    except ValueError as error:
        sys.exit(str(error))
