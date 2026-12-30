from hashlib import sha256
from types import SimpleNamespace
from unittest import IsolatedAsyncioTestCase
from unittest.mock import patch

from PIL import Image

from app.modules.catalogue import media, packshot


class PackshotTests(IsolatedAsyncioTestCase):
    def test_cutout_keeps_printed_background_around_logo(self):
        mask = Image.new("L", (240, 240))
        mask.paste(255, (60, 60, 180, 180))
        with (
            patch.object(packshot.Path, "is_file", return_value=True),
            patch.object(packshot, "_session"),
            patch("rembg.remove", return_value=mask),
        ):
            self.assertIsNone(packshot._cutout(Image.new("RGB", mask.size, "orange")))
            plain = Image.new("RGB", mask.size, "gray")
            plain.paste("red", (60, 60, 180, 180))
            self.assertIsNotNone(packshot._cutout(plain))

    async def test_legacy_preview_uses_checked_original(self):
        original = packshot.encode(Image.new("RGB", (240, 240), "orange"))
        row = SimpleNamespace(
            object_key="private/catalogue-media/store/item/source-" + "0" * 64,
            store_id="store", id="item", size_bytes=len(original),
            checksum=sha256(original).hexdigest(),
        )
        with patch.object(media, "_get_object", return_value=original) as read:
            preview = await media._render_packshot(row, 200)
            read.assert_called_once_with(row.object_key)
            self.assertEqual(preview, packshot.render(original, size=200))
            row.checksum = "invalid"
            with self.assertRaises(media.CommandProblem):
                await media._render_packshot(row, 200)

    async def test_new_preview_checks_studio_digest(self):
        master = packshot.encode(Image.new("RGB", (1200, 1200), "orange"))
        row = SimpleNamespace(
            object_key="private/catalogue-media/store/item/source-v2-" + sha256(master).hexdigest(),
            store_id="store", id="item",
        )
        with patch.object(media, "_get_object", return_value=master) as read:
            self.assertEqual(await media._render_packshot(row, 1200), master)
            read.assert_called_once_with(row.object_key + ".studio")
            read.return_value = b"damaged"
            with self.assertRaises(media.CommandProblem):
                await media._render_packshot(row, 1200)
