from decimal import Decimal
from types import SimpleNamespace
from unittest import IsolatedAsyncioTestCase
from unittest.mock import AsyncMock, patch
from uuid import uuid4

from app.modules.catalogue import marketing_web
from app.modules.catalogue import media_router as router


class MarketingDiscoveryTests(IsolatedAsyncioTestCase):
    def setUp(self):
        self.product = SimpleNamespace(
            brand="KENT", name="Glue Stick", variant="KS-152",
            catalogue_brand="KENT", catalogue_name="Glue Stick", catalogue_variant="KS-152",
            net_quantity=Decimal("15.0000"), quantity_unit="g",
        )
        self.photo = uuid4()

    async def discover(self, codes, barcode, commons, web):
        with (
            patch.object(router, "_image_scope", return_value=(self.product, codes, "food")),
            patch.object(router, "_front_photos", return_value=[SimpleNamespace(id=self.photo)]),
            patch.object(router.image_discovery, "cached_discovery", barcode),
            patch.object(router.marketing_commons, "cached_commons", commons),
            patch.object(router.marketing_web, "cached_web", web),
        ):
            result = await router._discover_images(None, uuid4(), uuid4(), refresh=True)
        self.assertEqual(result.receiver_photos, [self.photo])
        return result

    async def test_mixed_providers_survive_individual_failures(self):
        def candidate(provider):
            return router.image_discovery.ImageCandidate(
                provider=provider, source=provider, barcode="123",
                source_url="https://example.org", token=provider,
            ), "unused"

        barcode = AsyncMock(side_effect=[(candidate("food"), False), TimeoutError()])
        result = await self.discover(
            ["123"], barcode, AsyncMock(side_effect=ValueError()),
            AsyncMock(return_value=([candidate("web")], False)),
        )
        self.assertEqual([c.provider for c in result.candidates], ["food", "web"])
        self.assertEqual(result.unavailable, ["Open Products Facts", "Wikimedia Commons"])

    async def test_no_barcode_and_external_search_down(self):
        barcode = AsyncMock()
        result = await self.discover(
            [], barcode, AsyncMock(return_value=([], False)), AsyncMock(side_effect=TimeoutError())
        )
        barcode.assert_not_called()
        self.assertEqual(result.unavailable, ["Web image search"])
        self.assertEqual(result.candidates, [])

    def test_size_and_variant_queries(self):
        query = marketing_web.query_for(self.product, "123")
        self.assertEqual(query.splitlines(), [
            "KENT Glue Stick 15g", "KENT Glue Stick KS-152", "KENT Glue Stick",
        ])
        rows = [
            dict(title=f"Kent Glue Stick {size} grams", url="https://example.org/item",
                 thumbnail=f"https://tse1.mm.bing.net/th?id=OIP.{size}")
            for size in (35, 15)
        ]
        matches = marketing_web.parse_free_results(rows, "123", query.splitlines()[0])
        self.assertEqual([c.product_name for c, _ in matches], ["Kent Glue Stick 15 grams"])
