from types import SimpleNamespace
from unittest import IsolatedAsyncioTestCase
from unittest.mock import AsyncMock, patch
from uuid import uuid4

from pydantic import ValidationError

from app.core.problems import CommandProblem
from app.modules.catalogue import media_router as api


class SmartPhotoTests(IsolatedAsyncioTestCase):
    def setUp(self):
        self.store, self.version, self.key = uuid4(), uuid4(), uuid4()
        self.actor = SimpleNamespace(user_id=uuid4())
        self.gtin = "08909106065949"
        self.preview = api.smart_consumer.Preview(
            gtin=self.gtin,
            name="Shampoo",
            brand="Clinic Plus",
            description=None,
            manufacturer=None,
            country=None,
            category=None,
            photos={"front": "YQ==", "back": "Yg=="},
        )
        self.body = dict(
            gtin=self.gtin,
            photos=self.preview.digests,
            publish=True,
            rights_reason="Test permission only",
            exact_match_confirmed=True,
            permission_confirmed=True,
        )
        self.old = SimpleNamespace(id=uuid4(), checksum="old", state="PUBLISHED", display_order=0)
        self.db = AsyncMock()
        self.db.scalars.return_value = [self.old]
        self.calls = []
        self.results = {}
        self.reject = False

    async def run_request(self, **changes):
        body = api.SmartPhotoRequest(**(self.body | changes))
        version = SimpleNamespace(sku_id=uuid4(), catalogue_name="Shampoo")

        async def execute(*args):
            return await args[-1]()

        async def upload(db, store, version_id, actor, key, alt, order, image):
            status = api.media.MediaStatus(
                id=uuid4(),
                version_id=version_id,
                display_order=order,
                alt_text=alt,
                width=100,
                height=100,
                state="UPLOADED",
            )
            self.results[status.id] = status
            return status

        async def change(db, store, identifier, actor, key, action):
            self.calls.append((identifier, action))
            if self.reject and len(self.calls) == 2:
                raise CommandProblem(409, "PRODUCT_MEDIA_PRODUCT_NOT_ELIGIBLE")
            if action == "publish":
                self.results[identifier].state = "PUBLISHED"
                return self.results[identifier]

        with (
            patch.object(api, "_staff", AsyncMock()),
            patch.object(api, "commit_command", execute),
            patch.object(
                api, "_image_scope", AsyncMock(return_value=(version, [self.gtin], "beauty"))
            ),
            patch.object(api, "lock_sku", AsyncMock()),
            patch.object(api, "record_event"),
            patch.object(api.smart_consumer, "lookup", AsyncMock(return_value=self.preview)),
            patch.object(
                api.media,
                "normalize_image",
                side_effect=lambda _, b: SimpleNamespace(checksum=b.hex()),
            ),
            patch.object(api.media, "upload_media", upload),
            patch.object(api.media, "change_media", change),
        ):
            return await api.save_smart_photos(
                self.store, self.version, self.db, self.actor, self.key, body
            )

    async def test_replace_only_after_publishing_both(self):
        result = await self.run_request(replace_id=self.old.id)
        self.assertEqual([x.alt_text for x in result.images], ["Shampoo (front)", "Shampoo (back)"])
        self.assertEqual(result.images[0].display_order, 0)
        self.assertEqual(
            self.calls, [(x.id, "publish") for x in result.images] + [(self.old.id, "archive")]
        )

    async def test_second_image_failure_never_archives_old(self):
        self.reject = True
        with self.assertRaises(CommandProblem):
            await self.run_request(replace_id=self.old.id)
        self.assertNotIn((self.old.id, "archive"), self.calls)

    async def test_private_back_only(self):
        result = await self.run_request(
            publish=False, photos={"back": self.preview.digests["back"]}
        )
        self.assertEqual(result.images[0].state, "UPLOADED")
        self.assertEqual(result.images[0].display_order, 1)
        self.assertEqual(self.calls, [])

    async def test_stale_or_unauthorized(self):
        for changes in (
            {"permission_confirmed": False},
            {"exact_match_confirmed": False},
            {"photos": {}},
        ):
            with self.assertRaises(ValidationError):
                await self.run_request(**changes)
        for changes in (
            {"gtin": "08906036670878"},
            {"photos": {"back": "a" * 64}},
            {"replace_id": uuid4()},
            {"publish": False, "replace_id": self.old.id},
        ):
            with self.assertRaises(CommandProblem):
                await self.run_request(**changes)
        self.assertEqual(self.calls, [])
        self.assertEqual(self.results, {})
