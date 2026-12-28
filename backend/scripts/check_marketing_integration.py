import asyncio
from decimal import Decimal
from io import BytesIO
from types import SimpleNamespace

from PIL import Image
from sqlalchemy import select

from app.core.problems import CommandProblem
from app.db.session import SessionFactory, engine
from app.modules.catalogue.marketing_web import enabled, parse_results
from app.modules.catalogue.media_router import (
    discover_images,
    identity_checks,
    private_media_preview,
    review_media,
    suggested_preview,
)
from app.modules.identity.authorization import ActorContext
from app.modules.identity.models import UserRole
from app.modules.ingestion.models import Draft

good = {
    "url": "https://manufacturer.example/item",
    "title": "Packshot",
    "thumbnail": {"src": "https://imgs.search.brave.com/example/rs:fit:500:0:0/test.jpg"},
}
bad = {
    "url": "https://manufacturer.example/item",
    "thumbnail": {"src": "https://127.0.0.1/private"},
}
assert len(parse_results({"results": [good, bad]}, "03017620422003")) == 1
assert (
    parse_results(
        {"results": [{"url": "javascript:alert(1)", "thumbnail": good["thumbnail"]}]},
        "03017620422003",
    )
    == []
)
checks = identity_checks(
    SimpleNamespace(
        name="Nutella",
        brand="Ferrero",
        variant=None,
        net_quantity=Decimal("400"),
        quantity_unit="g",
    ),
    {"name": "Nutella", "net_quantity": "350", "quantity_unit": "g"},
)
assert checks == {
    "name": "MATCH",
    "brand": "UNREADABLE",
    "net_quantity": "DIFFERENT",
    "quantity_unit": "MATCH",
}
print(
    "PASS: web result validation, AI match/mismatch/missing states; optional web configured:",
    enabled(),
    flush=True,
)


async def main():
    async with SessionFactory() as db:
        draft = await db.scalar(
            select(Draft)
            .where(Draft.state == "SUBMITTED", Draft.submitted_version_id.is_not(None))
            .limit(1)
        )
        if draft:
            manager = await db.scalar(
                select(UserRole.user_id)
                .where(
                    UserRole.store_id == draft.store_id,
                    UserRole.role_code == "MANAGER",
                    UserRole.revoked_at.is_(None),
                )
                .limit(1)
            )
            if manager:
                actor = ActorContext(manager, True)
                result = await discover_images(
                    draft.store_id, draft.submitted_version_id, db, actor
                )
                print(
                    "Scoped discovery OK:",
                    result.registered_name,
                    "front photos:",
                    len(result.receiver_photos),
                    flush=True,
                )
                if result.receiver_photos:
                    response = await suggested_preview(
                        draft.store_id,
                        draft.submitted_version_id,
                        db,
                        actor,
                        "receiver",
                        evidence_id=result.receiver_photos[0],
                    )
                    with Image.open(BytesIO(response.body)) as picture:
                        assert picture.size == (1000, 1000) and picture.format == "WEBP"
                    print("Private Receiver image normalization OK", flush=True)
                saved = await review_media(draft.store_id, draft.submitted_version_id, db, actor)
                if saved:
                    response = await private_media_preview(draft.store_id, saved[0].id, db, actor)
                    assert response.media_type == "image/webp" and response.body
                    print("Saved product media preview OK", flush=True)
                try:
                    await discover_images(
                        draft.store_id, draft.submitted_version_id, db, ActorContext(manager, False)
                    )
                except CommandProblem:
                    print("MFA authorization protection OK", flush=True)
                else:
                    raise AssertionError("Expected MFA protection")
    await engine.dispose()


asyncio.run(main())
