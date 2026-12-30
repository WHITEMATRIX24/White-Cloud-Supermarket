from unittest import IsolatedAsyncioTestCase
from unittest.mock import AsyncMock, patch

from app.modules.catalogue.smart_consumer import Preview
from scripts import review_smart_consumer as report

CODE = "08901396350200"


class ReviewTests(IsolatedAsyncioTestCase):
    def test_validation(self):
        self.assertEqual(report.codes([CODE, "", CODE[1:]]), [CODE])
        for bad in ("", "00000000", CODE[:-1] + "1", "DEMO-1"):
            with self.assertRaises(ValueError):
                report.codes([bad])

    async def test_review(self):
        item = Preview(
            gtin=CODE,
            name="<pack>",
            brand=None,
            manufacturer=None,
            country=None,
            category=None,
            description=None,
            photos={"front": "YWJj"},
        )
        with patch.object(report, "lookup", AsyncMock(side_effect=[item, None])) as lookup:
            html = "".join([s async for s in report.review([CODE, CODE, "08902080104345"])])
        self.assertEqual(lookup.await_count, 2)
        self.assertIn("&lt;pack&gt;", html)
        self.assertIn("base64,YWJj", html)
        self.assertEqual(html.count("No preview returned"), 1)
        self.assertIn("No verified match returned", html)
