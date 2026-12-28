"""No-key Commons discovery. Search suggestions are not identity or rights certification."""

import asyncio
import json
from datetime import UTC, datetime, timedelta
from hashlib import sha256
from urllib.parse import quote, urlsplit

import httpx
from sqlalchemy.dialects.postgresql import insert

from app.core.problems import CommandProblem
from app.db.session import SessionFactory
from app.modules.catalogue.image_discovery import (
    ImageCandidate,
    bounded_get,
    recent_image,
    remember_image,
    square_packshot,
)
from app.modules.ingestion.models import ProviderCache

USER_AGENT = "WhiteCloudSupermarket/0.1 (catalogue image review)"
API = "https://commons.wikimedia.org/w/api.php"


def query_for(version):
    if version.brand == "White Cloud Demo":
        from app.modules.catalogue.image_discovery import sample_image_query

        return sample_image_query(version)
    return " ".join(
        dict.fromkeys(str(x).strip() for x in (version.brand, version.name, version.variant) if x)
    )[:180]


def valid_url(value):
    if not isinstance(value, str) or len(value) > 2048:
        return False
    try:
        u = urlsplit(value)
        return (
            u.scheme == "https"
            and u.netloc == "upload.wikimedia.org"
            and u.path.startswith("/wikipedia/commons/")
            and not u.query
            and not u.fragment
        )
    except ValueError:
        return False


def parse_results(payload, barcode):
    if not isinstance(payload, dict) or not isinstance(payload.get("query"), dict):
        return []
    result = []
    for page in payload["query"].get("pages", []):
        if not isinstance(page, dict):
            continue
        title = page.get("title")
        infos = page.get("imageinfo")
        if (
            not isinstance(title, str)
            or not title.startswith("File:")
            or not isinstance(infos, list)
            or not infos
            or not isinstance(infos[0], dict)
        ):
            continue
        info = infos[0]
        url = info.get("thumburl") or info.get("url")
        if info.get("mime") not in {"image/jpeg", "image/png", "image/webp"} or not valid_url(url):
            continue
        meta = info.get("extmetadata", {})

        def field(name, meta=meta):
            entry = meta.get(name, {}) if isinstance(meta, dict) else {}
            return entry.get("value", "") if isinstance(entry, dict) else ""

        license = field("LicenseShortName")
        # Only suggest Commons images that require no public attribution.
        if license not in {"CC0", "CC0 1.0", "Public domain"}:
            continue
        if str(field("AttributionRequired")).lower() != "false":
            continue
        result.append(
            (
                ImageCandidate(
                    provider="commons",
                    source="Wikimedia Commons — unverified identity",
                    barcode=barcode,
                    product_name=title[5:205],
                    source_url="https://commons.wikimedia.org/wiki/"
                    + quote(title.replace(" ", "_"), safe=":"),
                    license=str(license) + " — verify packaging rights and exact variant at source",
                    token=sha256(url.encode()).hexdigest(),
                ),
                url,
            )
        )
        if len(result) == 3:
            break
    return result


async def search(query, barcode):
    if not query.strip():
        return [], False
    params = {
        "action": "query",
        "format": "json",
        "formatversion": "2",
        "generator": "search",
        "gsrsearch": query + " filetype:bitmap",
        "gsrnamespace": 6,
        "gsrlimit": 12,
        "prop": "imageinfo",
        "iiprop": "url|mime|extmetadata",
        "iiurlwidth": 600,
        "iiextmetadatafilter": "LicenseShortName|AttributionRequired",
    }
    try:
        async with asyncio.timeout(7):
            async with httpx.AsyncClient(
                follow_redirects=False,
                trust_env=False,
                timeout=5,
                headers={"User-Agent": USER_AGENT},
            ) as client:
                async with client.stream("GET", API, params=params) as response:
                    if response.status_code != 200:
                        return [], True
                    data = bytearray()
                    async for chunk in response.aiter_bytes(chunk_size=16384):
                        data.extend(chunk)
                        if len(data) > 512 * 1024:
                            return [], True
        return parse_results(json.loads(data), barcode), False
    except (httpx.HTTPError, TimeoutError, ValueError, TypeError):
        return [], True


async def cached_commons(query, barcode, refresh=False):
    key = sha256(f"marketing-commons-v1:{barcode}:{query}".encode()).hexdigest()
    async with SessionFactory() as db:
        row = await db.get(ProviderCache, key)
        if not refresh and row and row.expires_at > datetime.now(UTC):
            results = []
            for item in row.result.get("items", []):
                c = ImageCandidate.model_validate(item["candidate"])
                url = item["url"]
                if (
                    c.provider == "commons"
                    and c.barcode == barcode
                    and valid_url(url)
                    and c.token == sha256(url.encode()).hexdigest()
                ):
                    results.append((c, url))
            return results, bool(row.result.get("failed"))
    found, failed = await search(query, barcode)
    result = {
        "items": [{"candidate": c.model_dump(mode="json"), "url": url} for c, url in found],
        "failed": failed,
    }
    expires = datetime.now(UTC) + timedelta(seconds=60 if failed else 1800)
    async with SessionFactory.begin() as db:
        await db.execute(
            insert(ProviderCache)
            .values(key=key, result=result, expires_at=expires)
            .on_conflict_do_update(
                index_elements=[ProviderCache.key], set_={"result": result, "expires_at": expires}
            )
        )
    return found, failed


async def commons_image(query, barcode, token):
    found, _ = await cached_commons(query, barcode)
    selected = next(((c, url) for c, url in found if c.token == token), None)
    if not selected:
        return None
    candidate, url = selected
    cached = recent_image("commons", barcode, token)
    if cached:
        return candidate, cached
    if not valid_url(url):
        return None
    try:
        status, mime, data = await bounded_get(
            url, 4 * 1024 * 1024, "image/jpeg,image/png,image/webp"
        )
        if status == 200 and mime in {"image/jpeg", "image/png", "image/webp"}:
            return candidate, remember_image("commons", barcode, token, square_packshot(mime, data))
    except (httpx.HTTPError, TimeoutError, ValueError, CommandProblem):
        pass
    return None
