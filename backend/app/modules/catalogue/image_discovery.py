"""Barcode-linked image suggestions, not approved customer media."""

import asyncio
import json
import logging
import re
from collections import OrderedDict
from datetime import UTC, datetime, timedelta
from hashlib import sha256
from io import BytesIO
from time import monotonic
from typing import Literal
from urllib.parse import urlsplit

import httpx
from PIL import Image
from pydantic import BaseModel
from sqlalchemy.dialects.postgresql import insert

from app.core.problems import CommandProblem
from app.db.session import SessionFactory
from app.modules.catalogue.barcodes import BarcodeScheme, normalize_barcode
from app.modules.catalogue.media import ImageUpload, normalize_image
from app.modules.ingestion.models import ProviderCache

Provider = Literal["food", "beauty", "products"]
SOURCES = {
    "food": ("Open Food Facts", "world.openfoodfacts.org", "images.openfoodfacts.org"),
    "beauty": ("Open Beauty Facts", "world.openbeautyfacts.org", "images.openbeautyfacts.org"),
    "products": (
        "Open Products Facts",
        "world.openproductsfacts.org",
        "images.openproductsfacts.org",
    ),
}
LICENSE = "Check image attribution and reuse terms at the original source"


class ImageCandidate(BaseModel):
    provider: Literal["food", "beauty", "products", "commons", "web"]
    source: str
    barcode: str
    product_name: str | None = None
    brand: str | None = None
    quantity: str | None = None
    source_url: str
    license: str = LICENSE
    token: str


class DiscoveryResult(BaseModel):
    candidates: list[ImageCandidate]
    unavailable: list[str]


def same_gtin(first: str, second: str) -> bool:
    try:
        return normalize_barcode(BarcodeScheme.GTIN, first) == normalize_barcode(
            BarcodeScheme.GTIN, second
        )
    except (ValueError, TypeError):
        return False


def valid_image_url(provider: Provider, barcode: str, url: object) -> bool:
    if not isinstance(url, str) or len(url) > 512:
        return False
    try:
        parsed = urlsplit(url)
        if (
            parsed.scheme != "https"
            or parsed.netloc
            not in (
                {SOURCES[provider][2], "images.openfoodfacts.org"}
                if provider == "products"
                else {SOURCES[provider][2]}
            )
            or parsed.query
            or parsed.fragment
        ):
            return False
        match = re.fullmatch(
            r"/images/products/([0-9/]+)/front(?:_[a-z]{2,3})?\.[0-9]+\.(?:400|200|100|full)\.jpg",
            parsed.path,
        )
        return bool(match and same_gtin(barcode, match.group(1).replace("/", "")))
    except ValueError:
        return False


def _text(value: object) -> str | None:
    return value.strip()[:200] if isinstance(value, str) and value.strip() else None


def parse_candidate(provider: Provider, barcode: str, payload: object):
    if not isinstance(payload, dict) or payload.get("status") != 1:
        return None
    product = payload.get("product")
    if not isinstance(product, dict) or not same_gtin(barcode, str(product.get("code", ""))):
        return None
    url = product.get("image_front_url")
    if not valid_image_url(provider, barcode, url):
        return None
    source, host, _ = SOURCES[provider]
    return ImageCandidate(
        provider=provider,
        source=source,
        barcode=barcode,
        product_name=_text(product.get("product_name")),
        brand=_text(product.get("brands")),
        quantity=_text(product.get("quantity")),
        source_url=f"https://{host}/product/{str(product['code']).strip()}",
        token=sha256(url.encode()).hexdigest(),
    ), url


async def bounded_get(url: str, maximum: int, accept: str):
    async with asyncio.timeout(8):
        async with httpx.AsyncClient(
            follow_redirects=False,
            trust_env=False,
            timeout=6.0,
            headers={
                "User-Agent": "WhiteCloudSupermarket/0.1 (catalogue image review)",
                "Accept": accept,
            },
        ) as client:
            async with client.stream("GET", url) as response:
                if response.status_code != 200:
                    return response.status_code, "", b""
                data = bytearray()
                async for chunk in response.aiter_bytes(chunk_size=16384):
                    data.extend(chunk)
                    if len(data) > maximum:
                        raise ValueError("Response too large")
                return 200, response.headers.get("content-type", "").split(";")[0], bytes(data)


async def discover_one(provider: Provider, barcode: str):
    canonical = normalize_barcode(BarcodeScheme.GTIN, barcode)
    _, host, _ = SOURCES[provider]
    # Open product databases commonly use the unpadded EAN-13.
    codes = list(
        dict.fromkeys([canonical[1:] if canonical.startswith("0") else canonical, canonical])
    )
    for size in (12, 8):
        if canonical[:-size] == "0" * (14 - size):
            codes.append(canonical[-size:])
    try:
        for code in dict.fromkeys(codes):
            url = f"https://{host}/api/v2/product/{code}.json?fields=code,product_name,brands,quantity,image_front_url"
            status, _, body = await bounded_get(url, 256 * 1024, "application/json")
            if status == 200:
                result = parse_candidate(provider, canonical, json.loads(body))
                if result:
                    return result, False
            elif status != 404:
                return None, True
        return None, False
    except (httpx.HTTPError, TimeoutError, ValueError, TypeError):
        return None, True


async def cached_discovery(provider: Provider, barcode: str, *, refresh: bool = False):
    canonical = normalize_barcode(BarcodeScheme.GTIN, barcode)
    key = sha256(f"marketing-image-v1:{provider}:{canonical}".encode()).hexdigest()
    async with SessionFactory() as db:
        cached = await db.get(ProviderCache, key)
        if not refresh and cached and cached.expires_at > datetime.now(UTC):
            data = cached.result
            if not data.get("candidate"):
                return None, bool(data.get("failed"))
            candidate = ImageCandidate.model_validate(data["candidate"])
            url = data.get("url")
            if (
                candidate.provider == provider
                and candidate.barcode == canonical
                and valid_image_url(provider, canonical, url)
            ):
                return (candidate, url), False
    found, failed = await discover_one(provider, canonical)
    payload = {
        "candidate": found[0].model_dump(mode="json") if found else None,
        "url": found[1] if found else None,
        "failed": failed,
    }
    expires = datetime.now(UTC) + timedelta(seconds=45 if failed else 3600 if found else 600)
    async with SessionFactory.begin() as db:
        await db.execute(
            insert(ProviderCache)
            .values(key=key, result=payload, expires_at=expires)
            .on_conflict_do_update(
                index_elements=[ProviderCache.key], set_={"result": payload, "expires_at": expires}
            )
        )
    return found, failed


async def warm_discovery(
    barcode: str, provider: Provider, query: str = "", commons_query: str = ""
) -> None:
    try:
        sources = list(dict.fromkeys([provider, "products"]))
        results = await asyncio.gather(*(cached_discovery(source, barcode) for source in sources))
        for source, (found, _) in zip(sources, results, strict=True):
            if found:
                await candidate_image(source, barcode, found[0].token)
        if commons_query:
            from app.modules.catalogue.marketing_commons import cached_commons

            await cached_commons(commons_query, barcode)
        if query:
            from app.modules.catalogue.marketing_web import cached_web

            await cached_web(query, barcode)
    except Exception:
        logging.getLogger(__name__).warning("Product image prefetch failed; review can retry")


def square_packshot(mime: str, raw: bytes) -> ImageUpload:
    normalized = normalize_image(mime, raw)
    with Image.open(BytesIO(normalized.data)) as source:
        source.thumbnail((900, 900), Image.Resampling.LANCZOS)
        canvas = Image.new("RGB", (1000, 1000), "white")
        canvas.paste(
            source.convert("RGB"), ((1000 - source.width) // 2, (1000 - source.height) // 2)
        )
        output = BytesIO()
        canvas.save(output, format="WEBP", quality=86, method=4)
    return ImageUpload(output.getvalue(), "image/webp", 1000, 1000)


_images: OrderedDict[tuple[str, str, str], tuple[float, ImageUpload]] = OrderedDict()


def recent_image(provider: str, barcode: str, token: str) -> ImageUpload | None:
    key = (provider, barcode, token)
    value = _images.get(key)
    if value and value[0] > monotonic():
        _images.move_to_end(key)
        return value[1]
    _images.pop(key, None)
    return None


def remember_image(provider: str, barcode: str, token: str, image: ImageUpload) -> ImageUpload:
    key = (provider, barcode, token)
    _images[key] = (monotonic() + 600, image)
    _images.move_to_end(key)
    while (
        len(_images) > 16
        or sum(len(value[1].data) for value in _images.values()) > 16 * 1024 * 1024
    ):
        _images.popitem(last=False)
    return image


async def candidate_image(provider: Provider, barcode: str, token: str):
    found, _ = await cached_discovery(provider, barcode)
    if not found or found[0].token != token:
        return None
    candidate, url = found
    if not valid_image_url(provider, barcode, url) or sha256(url.encode()).hexdigest() != token:
        return None
    cached = recent_image(provider, candidate.barcode, token)
    if cached:
        return candidate, cached
    try:
        status, mime, data = await bounded_get(url, 4 * 1024 * 1024, "image/jpeg")
        if status == 200 and mime == "image/jpeg":
            return candidate, remember_image(
                provider, candidate.barcode, token, square_packshot(mime, data)
            )
    except (httpx.HTTPError, TimeoutError, ValueError, CommandProblem):
        return None
    return None


def sample_image_query(version) -> str:
    name = version.name.removeprefix("Demo ")
    return {
        "Apple Single": "single fresh red apple",
        "Apple Twin Pack": "two red apples twin pack",
        "Seasonal Fruit Trio": "apple orange guava fruit trio",
        "Apples Buy 2 Get 1": "three red apples",
        "Fruit Gift Hamper": "apple orange fruit gift hamper",
    }.get(name, name)[:180]
