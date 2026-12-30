"""Optional general-web image discovery. Results are not GTIN-verified."""

import asyncio
import json
import re
from datetime import UTC, datetime, timedelta
from hashlib import sha256
from urllib.parse import parse_qs, urlsplit

import httpx
from ddgs import DDGS
from sqlalchemy.dialects.postgresql import insert

from app.core.config import settings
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


def free_enabled() -> bool:
    return settings.app_env == "local" and settings.marketing_free_search_enabled


def enabled() -> bool:
    if free_enabled():
        return True
    key = settings.marketing_brave_api_key
    return bool(key and key.get_secret_value().strip())


def query_for(version, barcode: str) -> str:
    if version.brand == "White Cloud Demo":
        from app.modules.catalogue.image_discovery import sample_image_query

        exact = sample_image_query(version)
        broad = {
            "two red apples twin pack": "two red apples",
            "apple orange guava fruit trio": "apple orange guava",
            "apple orange fruit gift hamper": "fruit gift basket",
            "single fresh red apple": "red apple",
            "three red apples": "three apples",
        }.get(exact, exact)
        return "\n".join(dict.fromkeys([exact, broad]))
    # Registered fields only, never arbitrary external URLs or sensitive evidence.
    basic = " ".join(dict.fromkeys(str(x).strip() for x in (version.brand, version.name) if x))
    quantity = (
        f"{version.net_quantity.normalize():f}{version.quantity_unit}"
        if version.net_quantity is not None and version.quantity_unit
        else ""
    )
    broad = basic[:180]
    exact = " ".join(x for x in (basic, version.variant) if x)[:180]
    sized = f"{basic} {quantity}".strip()[:180] if quantity else ""
    if exact == broad and version.brand and version.name:
        broad = version.name.strip()[:180]
    return "\n".join(dict.fromkeys(q for q in (sized, exact, broad) if q)) or barcode


def _safe_page(value: object) -> bool:
    if not isinstance(value, str) or len(value) > 1024 or any(ord(c) < 32 for c in value):
        return False
    try:
        url = urlsplit(value)
        return bool(
            url.scheme == "https"
            and url.hostname
            and "." in url.hostname
            and not url.username
            and not url.password
            and not url.hostname.endswith((".local", ".internal"))
            and not re.fullmatch(r"[0-9.]+", url.hostname)
            and url.port in (None, 443)
        )
    except ValueError:
        return False


def _bing_thumbnail(value: object) -> bool:
    if not isinstance(value, str) or len(value) > 2048:
        return False
    try:
        u = urlsplit(value)
        return bool(
            u.scheme == "https"
            and re.fullmatch(r"tse?[1-4]\.mm\.bing\.net", u.netloc)
            and u.path == "/th"
            and not u.fragment
            and parse_qs(u.query).get("id", [""])[0].startswith("OIP.")
        )
    except ValueError:
        return False


def _proxy(value: object) -> bool:
    if _bing_thumbnail(value):
        return True
    if not isinstance(value, str) or len(value) > 4096:
        return False
    try:
        u = urlsplit(value)
        return (
            u.scheme == "https"
            and u.netloc == "imgs.search.brave.com"
            and bool(u.path)
            and not u.fragment
        )
    except ValueError:
        return False


def parse_results(payload: object, barcode: str):
    if not isinstance(payload, dict) or not isinstance(payload.get("results"), list):
        return []
    result = []
    seen = set()
    for item in payload["results"]:
        if not isinstance(item, dict) or not _safe_page(item.get("url")):
            continue
        thumb = item.get("thumbnail")
        url = thumb.get("src") if isinstance(thumb, dict) else None
        if not _proxy(url) or url in seen:
            continue
        seen.add(url)
        title = item.get("title")
        result.append(
            (
                ImageCandidate(
                    provider="web",
                    source="Web image search — unverified",
                    barcode=barcode,
                    product_name=title[:200] if isinstance(title, str) else None,
                    source_url=item["url"],
                    license="Confirm exact match and permission for image reuse",
                    token=sha256(url.encode()).hexdigest(),
                ),
                url,
            )
        )
        if len(result) >= 5:
            break
    return result


def parse_free_results(results, barcode: str, query: str):
    found = []
    seen = set()
    terms = set(re.findall(r"[a-z0-9]+", query.lower()))
    # Match product words even when a seller writes 15 g as 15gm or 15 grams.
    def words(value):
        normalized = re.sub(r"(\d)\s*(?:grams?|grm|gms?|g)\b", r"\1g", value.lower())
        normalized = re.sub(r"(\d)\s+(kg|ml|l)\b", r"\1\2", normalized)
        return set(re.findall(r"[a-z0-9]+", normalized))

    required = words(query)
    for item in results:
        if not isinstance(item, dict) or not _safe_page(item.get("url")):
            continue
        thumb = item.get("thumbnail")
        if not _bing_thumbnail(thumb) or thumb in seen:
            continue
        title = str(item.get("title") or "")[:200]
        seen.add(thumb)
        title_terms = words(title)
        if not required.issubset(title_terms):
            continue
        if "gun" in title_terms and "gun" not in terms:
            continue
        score = len(terms & title_terms)
        found.append(
            (
                score,
                ImageCandidate(
                    provider="web",
                    source="Free web search - unverified Bing thumbnail",
                    barcode=barcode,
                    product_name=title or None,
                    source_url=item["url"],
                    license="Confirm exact packaging and permission for commercial reuse",
                    token=sha256(thumb.encode()).hexdigest(),
                ),
                thumb,
            )
        )
    return [(c, url) for _, c, url in sorted(found, key=lambda row: -row[0])[:6]]


def _free_search_sync(query: str, barcode: str):
    try:
        results = DDGS(timeout=5).images(
            query, region="in-en", safesearch="on", max_results=8, backend="bing"
        )
        return parse_free_results(results, barcode, query), False
    except Exception:
        return [], True


async def _search(query: str, barcode: str):
    matches = {}
    failed = False
    try:
        async with asyncio.timeout(15):
            for part in list(dict.fromkeys(q.strip() for q in query.splitlines() if q.strip()))[:3]:
                rows, unavailable = await _search_one(part, barcode)
                failed |= unavailable
                for candidate, url in rows:
                    matches.setdefault(candidate.token, (candidate, url))
                if len(matches) >= 3 or unavailable:
                    break
    except TimeoutError:
        failed = True
    return list(matches.values())[:6], failed and not matches


async def _search_one(query: str, barcode: str):
    if free_enabled():
        return await asyncio.to_thread(_free_search_sync, query, barcode)

    key = settings.marketing_brave_api_key
    if not key or not key.get_secret_value().strip():
        return [], False
    try:
        async with asyncio.timeout(8):
            async with httpx.AsyncClient(
                follow_redirects=False, trust_env=False, timeout=6
            ) as client:
                async with client.stream(
                    "GET",
                    "https://api.search.brave.com/res/v1/images/search",
                    params={
                        "q": query,
                        "country": "IN",
                        "search_lang": "en",
                        "count": 8,
                        "safesearch": "strict",
                        "spellcheck": "false",
                    },
                    headers={
                        "Accept": "application/json",
                        "X-Subscription-Token": key.get_secret_value().strip(),
                    },
                ) as response:
                    if response.status_code != 200:
                        return [], True
                    body = bytearray()
                    async for chunk in response.aiter_bytes(chunk_size=16384):
                        body.extend(chunk)
                        if len(body) > 512 * 1024:
                            return [], True
        return parse_results(json.loads(body), barcode), False
    except (httpx.HTTPError, TimeoutError, ValueError, TypeError):
        return [], True


async def cached_web(query: str, barcode: str, *, refresh: bool = False):
    if not enabled():
        return [], False
    key = sha256(
        f"marketing-web-v4:{'free' if free_enabled() else 'brave'}:{barcode}:{query}".encode()
    ).hexdigest()
    async with SessionFactory() as db:
        cached = await db.get(ProviderCache, key)
        if cached and cached.expires_at > datetime.now(UTC) and not refresh:
            found = []
            for item in cached.result.get("items", []):
                c = ImageCandidate.model_validate(item["candidate"])
                url = item["url"]
                if (
                    c.provider == "web"
                    and c.barcode == barcode
                    and _proxy(url)
                    and _safe_page(c.source_url)
                    and c.token == sha256(url.encode()).hexdigest()
                ):
                    found.append((c, url))
            return found, bool(cached.result.get("failed"))
    found, failed = await _search(query, barcode)
    result = {
        "items": [{"candidate": c.model_dump(mode="json"), "url": url} for c, url in found],
        "failed": failed,
    }
    expires = datetime.now(UTC) + timedelta(seconds=120 if failed else 3600 if found else 600)
    async with SessionFactory.begin() as db:
        await db.execute(
            insert(ProviderCache)
            .values(key=key, result=result, expires_at=expires)
            .on_conflict_do_update(
                index_elements=[ProviderCache.key], set_={"result": result, "expires_at": expires}
            )
        )
    return found, failed


async def web_image(query: str, barcode: str, token: str):
    found, _ = await cached_web(query, barcode)
    selected = next(((c, url) for c, url in found if c.token == token), None)
    if not selected:
        return None
    candidate, url = selected
    cached = recent_image("web", barcode, token)
    if cached:
        return candidate, cached
    if not _proxy(url) or sha256(url.encode()).hexdigest() != token:
        return None
    try:
        status, mime, raw = await bounded_get(
            url, 4 * 1024 * 1024, "image/jpeg,image/png,image/webp"
        )
        if status == 200 and mime in {"image/jpeg", "image/png", "image/webp"}:
            return candidate, remember_image("web", barcode, token, square_packshot(mime, raw))
    except (httpx.HTTPError, TimeoutError, ValueError, CommandProblem):
        pass
    return None
