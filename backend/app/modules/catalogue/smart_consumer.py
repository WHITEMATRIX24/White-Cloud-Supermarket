"""Read-only Smart Consumer previews from public product page JSON-LD."""

import asyncio
import base64
import json
import re
from collections import OrderedDict
from hashlib import sha256
from html.parser import HTMLParser
from io import BytesIO
from time import monotonic

import httpx
from PIL import Image, ImageOps
from pydantic import BaseModel, Field, computed_field

from app.modules.catalogue.barcodes import BarcodeScheme, normalize_barcode
from app.modules.catalogue.image_discovery import bounded_get, same_gtin


class Preview(BaseModel):
    gtin: str
    name: str
    brand: str | None
    manufacturer: str | None
    country: str | None
    description: str | None
    category: str | None
    photos: dict[str, str]
    photo_status: dict[str, str] = Field(default_factory=dict)

    @computed_field
    @property
    def digests(self) -> dict[str, str]:
        return {
            side: sha256(data.encode("ascii")).hexdigest() for side, data in self.photos.items()
        }


class ProductPage(HTMLParser):
    def __init__(self):
        super().__init__()
        self.reading = False
        self.products = []
        self.images = []

    def handle_starttag(self, tag, attrs):
        attrs = dict(attrs)
        self.reading = tag == "script" and attrs.get("type") == "application/ld+json"
        if tag == "img":
            self.images.extend([attrs.get("src"), attrs.get("data-src")])
        elif tag == "meta" and (attrs.get("property") or attrs.get("name")) in (
            "og:image",
            "og:image:secure_url",
            "twitter:image",
        ):
            self.images.append(attrs.get("content"))
        elif tag == "link" and attrs.get("rel") == "image_src":
            self.images.append(attrs.get("href"))

    def handle_endtag(self, tag):
        if tag == "script":
            self.reading = False

    def handle_data(self, data):
        if self.reading:
            try:
                obj = json.loads(data)
            except json.JSONDecodeError:
                return
            nodes = obj.get("@graph", [obj]) if isinstance(obj, dict) else obj
            if isinstance(nodes, list):
                self.products.extend(
                    node
                    for node in nodes
                    if isinstance(node, dict) and node.get("@type") == "Product"
                )


def text(value):
    if isinstance(value, dict):
        value = value.get("name")
    return value.strip()[:400] if isinstance(value, str) and value.strip() else None


def parse_page(code, body):
    page = ProductPage()
    page.feed(body.decode("utf-8"))
    item = next(
        (
            node
            for node in page.products
            if text(node.get("name"))
            and same_gtin(code, str(node.get("gtin") or node.get("gtin13") or ""))
        ),
        None,
    )
    if not item:
        return None, {}
    result = Preview(
        gtin=code,
        name=text(item["name"]),
        brand=text(item.get("brand")),
        manufacturer=text(item.get("manufacturer")),
        country=text(item.get("countryOfOrigin")),
        description=text(item.get("description")),
        category=text(item.get("category")),
        photos={},
    )
    urls = {}
    images = item.get("image", [])
    for url in (images if isinstance(images, list) else [images]) + page.images:
        if isinstance(url, dict):
            url = url.get("contentUrl") or url.get("url")
        if not isinstance(url, str):
            continue
        match = re.fullmatch(
            r"https://api\.gs1datakart\.org/files/render\?file_key=(?:(?:public|product_upload)/)?"
            r"[0-9]{1,14}/([0-9]{8,14})/(?:\1|(?=[a-fA-F0-9]*[a-fA-F])[a-fA-F0-9]{13})"
            r"_([fb])\.(?:jpg|jpeg|png|webp)",
            url,
        )
        if match and same_gtin(code, match[1]):
            urls.setdefault("front" if match[2] == "f" else "back", url)
    return result, urls


def thumbnail(raw):
    with Image.open(BytesIO(raw), formats=["JPEG", "PNG", "WEBP"]) as im:
        if im.width * im.height > 20000000:
            return None
        im.thumbnail((1400, 1400), Image.Resampling.LANCZOS)
        output = BytesIO()
        ImageOps.exif_transpose(im).convert("RGB").save(output, "JPEG", quality=90)
        if output.tell() <= 1024 * 1024:
            return base64.b64encode(output.getvalue()).decode("ascii")


async def photo(url, timeout=5):
    try:
        async with asyncio.timeout(timeout):
            status, mime, raw = await bounded_get(url, 6 * 1024 * 1024, "image/*")
            if status == 200 and mime.startswith("image/"):
                return await asyncio.to_thread(thumbnail, raw)
    except (httpx.HTTPError, TimeoutError, ValueError, OSError, Image.DecompressionBombError):
        return None


_cache: OrderedDict[str, tuple[float, Preview]] = OrderedDict()
_slots = asyncio.Semaphore(3)


async def lookup(raw: str) -> Preview | None:
    try:
        code = normalize_barcode(BarcodeScheme.GTIN, raw)
        if not code.strip("0"):
            return None
        async with asyncio.timeout(10) as budget, _slots:
            cached = _cache.get(code)
            if cached and cached[0] > monotonic():
                return cached[1]
            status, _, body = await bounded_get(
                f"https://smartconsumer.org.in/01/{code}", 262144, "text/html"
            )
            if status != 200:
                return None
            data, urls = parse_page(code, body)
            if not data:
                return None
            sides = ("front", "back")
            data.photo_status = dict.fromkeys(sides, "missing")
            ordered = [side for side in sides if side in urls]
            # Let slow images fail individually before the overall lookup expires.
            remaining = budget.when() - asyncio.get_running_loop().time()
            timeout = min(5, max(0, remaining - 0.25))
            photos = await asyncio.gather(*(photo(urls[side], timeout) for side in ordered))
            for side, image in zip(ordered, photos, strict=True):
                if not image:
                    data.photo_status[side] = "failed"
                elif image in data.photos.values():
                    data.photo_status[side] = "duplicate"
                else:
                    data.photo_status[side] = "available"
                    data.photos[side] = image
            if "failed" in data.photo_status.values():
                return data
            _cache[code] = (monotonic() + (300 if data.photos else 30), data)
            while len(_cache) > 12:
                _cache.popitem(last=False)
            return data
    except (httpx.HTTPError, TimeoutError, ValueError, TypeError, AttributeError, RecursionError):
        return None
