"""Export public shopper data only. Run on the catalogue owner's machine."""
import argparse
from concurrent.futures import ThreadPoolExecutor
from hashlib import sha256
from io import BytesIO
import json
from pathlib import Path
from urllib.parse import urlencode
from urllib.request import build_opener, ProxyHandler, HTTPRedirectHandler
from uuid import UUID, uuid4
from zipfile import ZIP_DEFLATED, ZipFile

from PIL import Image
from preview import Preview, ROOT


class LocalOnly(HTTPRedirectHandler):
    def redirect_request(self, *args, **kwargs):
        return None


def get(path, **params):
    url = "http://127.0.0.1:8000/v1" + path + "?" + urlencode(params)
    with build_opener(ProxyHandler({}), LocalOnly()).open(url, timeout=60) as response:
        if response.headers.get_content_type() == "application/json":
            return json.load(response)
        data = response.read()
        with Image.open(BytesIO(data)) as image:
            if image.format != "WEBP" or any(k in image.info for k in ("xmp", "exif", "icc_profile")):
                raise ValueError("Expected a published WebP without embedded metadata")
            image.load()
        return data


def export(directory, postcode):
    store = str(UUID(get("/serviceability", postal_code=postcode)["store_id"]))
    images = directory / "images"
    images.mkdir(parents=True, exist_ok=False)
    ids = {}

    def alias(value):
        if value is not None:
            return ids.setdefault(value, str(uuid4()))

    def save(data):
        key = sha256(data).hexdigest()
        (images / (key + ".webp")).write_bytes(data)
        return key

    categories = []
    for row in get("/catalogue/categories", store_id=store):
        key = row["image_checksum"]
        if key:
            key = save(get(f"/catalogue/categories/{row['id']}/image/{key}"))
        categories.append(dict(id=alias(row["id"]), parent_id=alias(row["parent_id"]),
                               name=row["name"], icon_key=row.get("icon_key"),
                               display_order=row.get("display_order"), image_checksum=key))

    products, galleries, media, sources = [], {}, {}, {}
    cursor = {}
    while True:
        page = get("/catalogue", store_id=store, limit=48, **cursor)
        for row in page["items"]:
            # Only fields read by decodeProduct. No operational IDs, declarations,
            # exact stock, supplier details, SKUs, URLs or private evidence.
            item = {k: row[k] for k in (
                "name", "brand", "variant", "product_type", "combo_contents",
                "net_quantity", "quantity_unit", "price_paise", "mrp_paise",
            )}
            item.update({k: alias(row[k]) for k in (
                "sku_id", "product_version_id", "category_id", "store_id"
            )})
            item["available"] = (12, 24, 6, 3)[len(products) % 4]
            item["label"] = {"declarations": {
                "manufacturer": {"state": "CAPTURED", "value": "Sample manufacturer"},
                "country_of_origin": {"state": "CAPTURED", "value": "Sample origin"},
            }}
            products.append(item)
        if not page["next_after"]:
            break
        cursor = {"after": page["next_after"]}
    if not products:
        raise ValueError("No published products")
    print(f"Found {len(products)} products and {len(categories)} categories", flush=True)

    def gallery(row):
        return get(f"/catalogue/product-media/{row}/items", store_id=store)

    original = {new: old for old, new in ids.items()}
    versions = [p["product_version_id"] for p in products]
    with ThreadPoolExecutor(4) as pool:
        for p, rows in zip(products, pool.map(gallery, [original[v] for v in versions]), strict=True):
            items = galleries[p["product_version_id"]] = []
            for photo in rows:
                index = len(items)
                side = "back" if photo["alt_text"].strip().lower().endswith("(back)") else "photo"
                key = alias(photo["id"])
                items.append(dict(id=key, alt_text=f"{p['name']} {side} {index + 1}"))
                sources[key] = photo["id"]

        def download(identifier):
            return get("/catalogue/media/" + identifier, store_id=store, size=1200)

        for key, data in zip(sources, pool.map(download, sources.values()), strict=True):
            media[key] = save(data)
            if len(media) % 40 == 0:
                print(f"Saved {len(media)} of {len(sources)} photos", flush=True)

    banners = []
    by_id = {p["sku_id"]: p for p in products}
    for row in get("/catalogue/banners", store_id=store):
        sku = ids.get(row["product"]["sku_id"])
        if sku in by_id:
            banners.append(dict(sku=sku, image=save(get("/catalogue/banners/" + row["id"],
                                                        store_id=store)), sample=False))
    if not banners:
        for p in products:
            photos = galleries[p["product_version_id"]]
            if photos and p["product_type"] in ("CUSTOM_COMBO", "PROMOTIONAL_COMBO"):
                banners.append(dict(sku=p["sku_id"], image=media[photos[0]["id"]], sample=True))
    payload = json.dumps(dict(store=alias(store), products=products, categories=categories,
                              galleries=galleries, media=media, banners=banners),
                         ensure_ascii=False, indent=2)
    if any(str(old) in payload for old in ids):
        raise ValueError("Original ID detected")
    (directory / "catalogue.json").write_text(payload, encoding="utf-8")
    print(f"Saved {len(media)} photos and {len(banners)} banners")


def package(directory, destination):
    """Package only referenced public artwork, data and the standalone launcher."""
    preview = Preview(directory)
    with ZipFile(destination, "x", compression=ZIP_DEFLATED) as bundle:
        for file in (ROOT / "preview.py", ROOT / "START-HERE.md", directory / "catalogue.json"):
            bundle.write(file, "customer-ui-preview/" + file.name)
        for digest in sorted(set(preview.assets.values())):
            name = f"images/{digest}.webp"
            bundle.write(directory / name, "customer-ui-preview/" + name)
    print(f"Private preview bundle saved to {destination}")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("directory", type=Path)
    parser.add_argument("--postcode", default="560001")
    parser.add_argument("--zip", type=Path)
    args = parser.parse_args()
    export(args.directory, args.postcode)
    if args.zip:
        package(args.directory, args.zip)
