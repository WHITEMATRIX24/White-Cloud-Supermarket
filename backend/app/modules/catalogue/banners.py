from asyncio import to_thread
from datetime import UTC, datetime
from typing import Annotated
from uuid import UUID, uuid4

from fastapi import File, Form, Response, UploadFile
from pydantic import AwareDatetime, BaseModel
from sqlalchemy import func, select

from app.core.idempotency import commit_command
from app.core.problems import CommandProblem
from app.modules.audit.service import record_event
from app.modules.catalogue import media
from app.modules.catalogue.media_models import HomeBanner
from app.modules.catalogue.models import ProductVersion
from app.modules.catalogue.publication import CatalogueItem, checkout_offer
from app.modules.catalogue.router import Actor, Db, RequestId
from app.modules.catalogue.versions import scoped_version
from app.modules.identity.authorization import PermissionCode
from app.modules.orders.router import _staff


class Schedule(BaseModel):
    starts_at: AwareDatetime
    ends_at: AwareDatetime
    checksum: str


class BannerStatus(BaseModel):
    id: UUID
    version_id: UUID
    starts_at: datetime
    ends_at: datetime
    name: str


class Campaign(BaseModel):
    id: UUID
    product: CatalogueItem
    ends_at: datetime


def status(row, product):
    return BannerStatus(
        id=row.id,
        version_id=row.version_id,
        name=product.catalogue_name,
        starts_at=row.starts_at,
        ends_at=row.ends_at,
    )


def register(router):
    router.add_api_route("/manager/stores/{store_id}/banners", listing, methods=["GET"])
    router.add_api_route(
        "/manager/stores/{store_id}/products/{version_id}/banners", schedule, methods=["POST"]
    )
    router.add_api_route(
        "/manager/stores/{store_id}/banners/{banner_id}/stop", stop, methods=["POST"]
    )
    router.add_api_route(
        "/manager/stores/{store_id}/banners/{banner_id}/preview", preview, response_class=Response
    )
    router.add_api_route("/catalogue/banners", active)
    router.add_api_route("/catalogue/banners/{banner_id}", artwork, response_class=Response)


async def listing(store_id: UUID, db: Db, actor: Actor) -> list[BannerStatus]:
    await _staff(db, actor, PermissionCode.STORE_PUBLISH, store_id)
    rows = await db.execute(
        select(HomeBanner, ProductVersion)
        .join(ProductVersion)
        .where(
            HomeBanner.store_id == store_id,
            HomeBanner.stopped.is_(False),
            HomeBanner.ends_at > func.now(),
        )
        .order_by(HomeBanner.starts_at)
    )
    return [status(b, p) for b, p in rows]


async def schedule(
    store_id: UUID,
    version_id: UUID,
    db: Db,
    actor: Actor,
    key: RequestId,
    file: Annotated[UploadFile, File()],
    starts_at: Annotated[AwareDatetime, Form()],
    ends_at: Annotated[AwareDatetime, Form()],
) -> BannerStatus:
    await _staff(db, actor, PermissionCode.STORE_PUBLISH, store_id)
    try:
        raw = await file.read(media.MAX_PRODUCT_IMAGE_BYTES + 1)
        image = await to_thread(media.normalize_image, file.content_type or "", raw)
    finally:
        await file.close()
    if image.width < 720 or not 1.8 <= image.width / image.height <= 2.2:
        raise CommandProblem(422, "USE_LANDSCAPE_2_TO_1_MIN_720PX")

    async def execute():
        if ends_at <= starts_at or ends_at <= datetime.now(UTC):
            raise CommandProblem(422, "INVALID_BANNER_DATES")
        product = await scoped_version(db, store_id, version_id)
        row = HomeBanner(
            id=uuid4(),
            store_id=store_id,
            version_id=version_id,
            starts_at=starts_at,
            ends_at=ends_at,
            artwork=image.data,
            created_by=actor.user_id,
            stopped=False,
        )
        db.add(row)
        record_event(
            db,
            action="catalogue.banner.schedule",
            outcome="SUCCESS",
            target_type="banner",
            target_id=row.id,
            actor_user_id=actor.user_id,
            store_id=store_id,
            request_id=key,
            facts={"version": str(version_id), "checksum": image.checksum},
        )
        return status(row, product)

    return await commit_command(
        db,
        actor.user_id,
        key,
        f"banner:{store_id}:{version_id}",
        Schedule(starts_at=starts_at, ends_at=ends_at, checksum=image.checksum),
        BannerStatus,
        execute,
    )


async def stop(
    store_id: UUID, banner_id: UUID, db: Db, actor: Actor, key: RequestId
) -> BannerStatus:
    await _staff(db, actor, PermissionCode.STORE_PUBLISH, store_id)
    row = await db.get(HomeBanner, banner_id, with_for_update=True)
    if not row or row.store_id != store_id:
        raise CommandProblem(404, "BANNER_NOT_FOUND")
    result = status(row, await db.get(ProductVersion, row.version_id))
    if not row.stopped:
        row.stopped = True
        record_event(
            db,
            action="catalogue.banner.stop",
            outcome="SUCCESS",
            target_type="banner",
            target_id=row.id,
            actor_user_id=actor.user_id,
            store_id=store_id,
            request_id=key,
            facts={},
        )
    await db.commit()
    return result


async def eligible(db, row, now):
    if row.stopped or not row.starts_at <= now < row.ends_at:
        return None
    product = await db.get(ProductVersion, row.version_id)
    offer = await checkout_offer(db, row.store_id, product.sku_id, now)
    if offer and offer.version.id == row.version_id and offer.item.available > 0:
        return offer.item
    return None


async def active(store_id: UUID, db: Db) -> list[Campaign]:
    now = datetime.now(UTC)
    rows = await db.scalars(
        select(HomeBanner)
        .where(
            HomeBanner.store_id == store_id,
            HomeBanner.stopped.is_(False),
            HomeBanner.starts_at <= now,
            HomeBanner.ends_at > now,
        )
        .order_by(HomeBanner.starts_at.desc(), HomeBanner.id)
    )
    campaigns = []
    products = {}
    for row in rows:
        if row.version_id not in products:
            products[row.version_id] = await eligible(db, row, now)
        item = products[row.version_id]
        if item:
            campaigns.append(Campaign(id=row.id, product=item, ends_at=row.ends_at))
            if len(campaigns) == 8:
                break
    return campaigns


async def preview(store_id: UUID, banner_id: UUID, db: Db, actor: Actor) -> Response:
    await _staff(db, actor, PermissionCode.STORE_PUBLISH, store_id)
    return await serve(db, store_id, banner_id, True)


async def artwork(store_id: UUID, banner_id: UUID, db: Db) -> Response:
    return await serve(db, store_id, banner_id, False)


async def serve(db, store, identifier, private):
    row = await db.get(HomeBanner, identifier)
    if (
        not row
        or row.store_id != store
        or (not private and not await eligible(db, row, datetime.now(UTC)))
    ):
        raise CommandProblem(404, "BANNER_NOT_FOUND")
    data = await db.scalar(select(HomeBanner.artwork).where(HomeBanner.id == identifier))
    return Response(data, media_type="image/webp", headers={"Cache-Control": "private, no-store"})
