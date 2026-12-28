import asyncio
from io import BytesIO

from PIL import Image

from app.modules.catalogue.image_discovery import (
    cached_discovery,
    candidate_image,
    parse_candidate,
    same_gtin,
    square_packshot,
    valid_image_url,
)

code = "03017620422003"
url = "https://images.openfoodfacts.org/images/products/301/762/042/2003/front_en.1.400.jpg"
assert same_gtin(code, "3017620422003")
assert valid_image_url("food", code, url)
assert not valid_image_url("beauty", code, url)
assert not valid_image_url("food", code, url.replace("images.openfoodfacts.org", "localhost"))
assert not valid_image_url("food", code, url + "?x=1")
assert not valid_image_url("food", code, url.replace("2003", "2004"))
candidate = parse_candidate(
    "food", code, {"status": 1, "product": {"code": "3017620422003", "image_front_url": url}}
)
assert candidate and candidate[0].barcode == code
assert (
    parse_candidate("food", code, {"status": 1, "product": {"code": "123", "image_front_url": url}})
    is None
)
buf = BytesIO()
Image.new("RGB", (100, 200), "red").save(buf, format="JPEG")
a = square_packshot("image/jpeg", buf.getvalue())
assert a.width == a.height == 1000 and a.media_type == "image/webp"
assert a.checksum == square_packshot("image/jpeg", buf.getvalue()).checksum
print("PASS: matching, host and path validation, square normalization, stable checksum", flush=True)


async def main():
    from app.db.session import engine

    found, failed = await cached_discovery("food", code, refresh=True)
    print(
        "Live provider:", "match" if found else "unavailable" if failed else "no match", flush=True
    )
    if found:
        print("Name:", found[0].product_name, "Source:", found[0].source, flush=True)
        img = await candidate_image("food", code, found[0].token)
        print("Live image downloaded:", bool(img), flush=True)
    await engine.dispose()


asyncio.run(main())
