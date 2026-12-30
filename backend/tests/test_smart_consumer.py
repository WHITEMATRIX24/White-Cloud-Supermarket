import json
from unittest import IsolatedAsyncioTestCase
from unittest.mock import AsyncMock, patch

from app.modules.catalogue import smart_consumer as gs

CODE = "08906036670878"
URL = "https://api.gs1datakart.org/files/render?file_key=product_upload/890603667/8906036670878/8906036670878_f.jpg"


def page(**fields):
    product = {"@type": "Product", "name": "Ghee", "gtin": CODE[1:], **fields}
    return ('<script type="application/ld+json">' + json.dumps(product) + "</script>").encode()


class SmartConsumerTests(IsolatedAsyncioTestCase):
    def test_fogg_legacy_links_and_matching_folder(self):
        code = "08908001158305"
        base = "https://api.gs1datakart.org/files/render?file_key=8908001158/8908001158305/"
        front = base + "5a4a329f37ff6_f.jpg"
        back = base + "8908001158305_b.jpg"
        _, urls = gs.parse_page(code, page(gtin=code[1:], image=[front, back]))
        self.assertEqual(urls, {"front": front, "back": back})
        for bad in (
            front.replace("8908001158305", "8906036670878"),
            front.replace("api.gs1datakart.org", "example.com"),
            back.replace("8908001158305_b", "8906036670878_b"),
            front + "&extra=1",
        ):
            self.assertEqual(gs.parse_page(code, page(gtin=code, image=bad))[1], {})

    def test_other_image_fields_require_matching_product(self):
        back = URL.replace("_f.jpg", "_b.jpg")
        for tag in (
            f'<meta property="og:image" content="{back}">',
            f'<img data-src="{back}">',
            f'<link rel="image_src" href="{back}">',
        ):
            body = page(image={"contentUrl": URL}) + tag.encode()
            self.assertEqual(gs.parse_page(CODE, body)[1], {"front": URL, "back": back})
            self.assertEqual(gs.parse_page(CODE, tag.encode()), (None, {}))

    async def test_partial_download_retries_and_missing_link(self):
        gs._cache.clear()
        self.addCleanup(gs._cache.clear)
        body = page(image=[URL, URL.replace("_f.jpg", "_b.jpg")])
        with (
            patch.object(gs, "bounded_get", AsyncMock(return_value=(200, "text/html", body))),
            patch.object(gs, "photo", AsyncMock(side_effect=["one", None, "one", "two"])),
        ):
            first = await gs.lookup(CODE)
            self.assertEqual(first.photo_status, {"front": "available", "back": "failed"})
            self.assertEqual((await gs.lookup(CODE)).photos, {"front": "one", "back": "two"})
        gs._cache.clear()
        with patch.object(gs, "bounded_get", AsyncMock(return_value=(200, "text/html", page()))):
            self.assertEqual(
                (await gs.lookup(CODE)).photo_status, {"front": "missing", "back": "missing"}
            )

    def test_product_match(self):
        self.assertIsNone(gs.parse_page(CODE, page(gtin="8908001246019"))[0])
        self.assertIsNone(gs.parse_page(CODE, b"<html></html>")[0])
        preview, urls = gs.parse_page(
            CODE,
            page(
                brand={"name": "Nandini"},
                image=[
                    URL,
                    URL.replace("api.gs1datakart.org", "example.com").replace("_f", "_b"),
                    URL.replace("8906036670878", "8908001246019").replace("_f", "_b"),
                ],
            ),
        )
        self.assertEqual(preview.brand, "Nandini")
        self.assertEqual(urls, {"front": URL})

    async def test_duplicate_photos(self):
        gs._cache.clear()
        self.addCleanup(gs._cache.clear)
        body = page(image=[URL, URL.replace("_f.jpg", "_b.jpg")])
        fetch = AsyncMock(return_value=(200, "text/html", body))
        with (
            patch.object(gs, "bounded_get", fetch),
            patch.object(gs, "photo", AsyncMock(return_value="same")),
        ):
            self.assertIsNone(await gs.lookup("12345"))
            self.assertIsNone(await gs.lookup("8906036670879"))
            fetch.assert_not_called()
            result = await gs.lookup(CODE)
            self.assertEqual(result.photos, {"front": "same"})
            self.assertEqual(result.photo_status["back"], "duplicate")
            self.assertEqual(await gs.lookup(CODE[1:]), result)
            fetch.assert_awaited_once()

    async def test_unavailable(self):
        with patch.object(gs, "bounded_get", AsyncMock(side_effect=TimeoutError)):
            self.assertIsNone(await gs.lookup("8908001246019"))
