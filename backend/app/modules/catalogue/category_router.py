import re
from asyncio import to_thread
from datetime import UTC, datetime
from hashlib import sha256
from io import BytesIO
from typing import Annotated, Literal
from uuid import UUID, uuid4

from botocore.exceptions import BotoCoreError, ClientError
from fastapi import APIRouter, File, Form, Query, Response, UploadFile
from PIL import Image, ImageOps
from pydantic import BaseModel, ConfigDict, Field, StringConstraints
from sqlalchemy import select, text

from app.core.idempotency import commit_command
from app.core.problems import CommandProblem
from app.modules.audit.service import record_event
from app.modules.catalogue.category_models import CategoryRequest
from app.modules.catalogue.commands import authorize
from app.modules.catalogue.models import Category
from app.modules.catalogue.publication_models import CategoryPublicationPolicy
from app.modules.catalogue.receiving import ReceivingChoice
from app.modules.catalogue.router import Actor, Db, RequestId, WorkflowRoute
from app.modules.catalogue.versions import DeclarationKey
from app.modules.identity.authorization import PermissionCode
from app.modules.ingestion.evidence import _get_object, _private_put

router = APIRouter(route_class=WorkflowRoute, tags=["category management"])
manager = "/manager/stores/{store_id}/categories"
requests = "/manager/stores/{store_id}/category-requests"
staff = "/staff/stores/{store_id}/receiving/category-requests"
Name = Annotated[str, StringConstraints(strip_whitespace=True, min_length=2, max_length=120)]
Reason = Annotated[str, StringConstraints(strip_whitespace=True, min_length=3, max_length=500)]
FoodFields = ("ingredients", "nutrition", "nutrition_basis", "allergens", "veg_non_veg", "fssai")


class CategoryInput(BaseModel):
    model_config = ConfigDict(extra="forbid")
    name: Name
    parent_id: UUID | None = None
    food: bool = False
    expiry_required: bool = False
    min_shelf_life_days: int = Field(default=0, ge=0, le=3650)
    additional_fields: list[DeclarationKey] = Field(default_factory=list, max_length=13)
    reason: Reason
    expected_revision: int = Field(default=0, ge=0)


IconKey = Literal["produce", "dairy", "pantry", "snacks", "drinks", "personal", "home", "basket"]
MAX_CATEGORY_IMAGE = 4 * 1024 * 1024


class CategoryView(BaseModel):
    image_checksum: str | None = None
    icon_key: str | None = None
    display_order: int | None = None
    presentation_revision: int = 0
    id: UUID
    name: str
    parent_id: UUID | None
    is_active: bool
    revision: int
    declarations: dict[str, list[str]]
    expiry_required: bool
    min_shelf_life_days: int


class CategorySubmission(BaseModel):
    model_config = ConfigDict(extra="forbid")
    name: Name
    parent_id: UUID | None = None
    reason: Reason


class CategoryDecision(BaseModel):
    model_config = ConfigDict(extra="forbid")
    outcome: Literal["APPROVED", "REJECTED"]
    reason: Reason
    food: bool = False
    expiry_required: bool = False
    min_shelf_life_days: int = Field(default=0, ge=0, le=3650)


class CategoryRequestView(BaseModel):
    model_config = ConfigDict(from_attributes=True)
    id: UUID
    name: str
    parent_id: UUID | None
    reason: str
    status: str
    category_id: UUID | None
    decision_reason: str | None
    created_at: datetime


class CategoryQueue(BaseModel):
    items: list[CategoryRequestView]
    next_after: UUID | None = None


def normalize(s: str) -> str:
    return re.sub(r"[^a-z0-9]", "", s.casefold())


async def all_categories(db):
    return list(await db.scalars(select(Category).order_by(Category.name)))


async def view(db, row):
    p = await db.get(CategoryPublicationPolicy, row.id)
    return CategoryView(
        id=row.id,
        image_checksum=row.image_checksum,
        icon_key=row.icon_key,
        display_order=row.display_order,
        presentation_revision=row.presentation_revision,
        name=row.name,
        parent_id=row.parent_id,
        is_active=row.is_active,
        revision=p.revision if p else 0,
        declarations=p.declarations if p else {},
        expiry_required=p.expiry_required if p else False,
        min_shelf_life_days=p.min_shelf_life_days if p else 0,
    )


async def write_category(db, store_id, actor_id, key, body, category_id=None):
    await db.execute(text("SELECT pg_advisory_xact_lock(746219133)"))
    rows = await all_categories(db)
    indexed = {r.id: r for r in rows}
    if not normalize(body.name):
        raise CommandProblem(422, "CATEGORY_NAME_INVALID")
    if any(
        normalize(r.name) == normalize(body.name)
        and r.parent_id == body.parent_id
        and r.id != category_id
        for r in rows
    ):
        raise CommandProblem(409, "CATEGORY_ALREADY_EXISTS")
    parent = body.parent_id
    seen = {category_id}
    while parent:
        if parent in seen or parent not in indexed or not indexed[parent].is_active:
            raise CommandProblem(422, "INVALID_CATEGORY_PARENT")
        seen.add(parent)
        parent = indexed[parent].parent_id
    if category_id:
        row = indexed.get(category_id)
        if not row:
            raise CommandProblem(404, "CATEGORY_NOT_FOUND")
        p = await db.get(CategoryPublicationPolicy, row.id, with_for_update=True)
        if (p.revision if p else 0) != body.expected_revision:
            raise CommandProblem(409, "REVISION_CONFLICT")
        row.name = body.name
        row.parent_id = body.parent_id
    else:
        row = Category(
            code="CAT-" + uuid4().hex[:24].upper(),
            name=body.name,
            parent_id=body.parent_id,
            is_active=True,
        )
        db.add(row)
        await db.flush()
        p = None
    if p is None:
        p = CategoryPublicationPolicy(
            category_id=row.id,
            revision=0,
            min_shelf_life_days=0,
            expiry_required=False,
            declarations={},
        )
    declarations = {"manufacturer": ["CAPTURED"]}
    # Manager changes can strengthen existing shared safety requirements, not remove them.
    declarations.update(p.declarations)
    if body.parent_id:
        inherited = await db.get(CategoryPublicationPolicy, body.parent_id)
        if inherited:
            for k, states in inherited.declarations.items():
                declarations[k] = sorted(set(declarations.get(k, states)) & set(states)) or [
                    "CAPTURED"
                ]
            p.expiry_required = p.expiry_required or inherited.expiry_required
            p.min_shelf_life_days = max(p.min_shelf_life_days, inherited.min_shelf_life_days)
    for field in [*body.additional_fields, *(FoodFields if body.food else ())]:
        declarations[field] = ["CAPTURED"]
    declarations["manufacturer"] = ["CAPTURED"]
    p.declarations = declarations
    p.expiry_required = p.expiry_required or body.expiry_required or body.food
    p.min_shelf_life_days = max(p.min_shelf_life_days, body.min_shelf_life_days)
    p.revision += 1
    db.add(p)
    await db.flush()
    record_event(
        db,
        action="category.manage",
        outcome="SUCCESS",
        target_type="category",
        target_id=row.id,
        actor_user_id=actor_id,
        store_id=store_id,
        request_id=key,
        facts={"name": row.name, "reason": body.reason, "revision": str(p.revision)},
    )
    return await view(db, row)


@router.get(manager)
async def list_categories(store_id: UUID, actor: Actor, db: Db) -> list[CategoryView]:
    await authorize(db, actor, store_id, PermissionCode.PRODUCT_APPROVE)
    return [await view(db, r) for r in await all_categories(db)]


@router.post(manager, status_code=201)
async def create_category(
    store_id: UUID, body: CategoryInput, actor: Actor, db: Db, key: RequestId
) -> CategoryView:
    await authorize(db, actor, store_id, PermissionCode.PRODUCT_APPROVE)
    return await commit_command(
        db,
        actor.user_id,
        key,
        f"category:create:{store_id}",
        body,
        CategoryView,
        lambda: write_category(db, store_id, actor.user_id, key, body),
    )


@router.put(manager + "/{category_id}")
async def update_category(
    store_id: UUID, category_id: UUID, body: CategoryInput, actor: Actor, db: Db, key: RequestId
) -> CategoryView:
    await authorize(db, actor, store_id, PermissionCode.PRODUCT_APPROVE)
    return await commit_command(
        db,
        actor.user_id,
        key,
        f"category:edit:{store_id}:{category_id}",
        body,
        CategoryView,
        lambda: write_category(db, store_id, actor.user_id, key, body, category_id),
    )


async def submit(db, store_id, actor_id, key, body):
    await db.execute(text("SELECT pg_advisory_xact_lock(746219133)"))
    rows = await all_categories(db)
    if body.parent_id and not any(r.id == body.parent_id and r.is_active for r in rows):
        raise CommandProblem(422, "INVALID_CATEGORY_PARENT")
    if not normalize(body.name):
        raise CommandProblem(422, "CATEGORY_NAME_INVALID")
    if any(
        normalize(r.name) == normalize(body.name) and r.parent_id == body.parent_id for r in rows
    ):
        raise CommandProblem(409, "CATEGORY_ALREADY_EXISTS")
    pending = await db.scalars(
        select(CategoryRequest).where(
            CategoryRequest.store_id == store_id, CategoryRequest.status == "PENDING"
        )
    )
    if any(
        normalize(r.name) == normalize(body.name) and r.parent_id == body.parent_id for r in pending
    ):
        raise CommandProblem(409, "CATEGORY_REQUEST_ALREADY_PENDING")
    row = CategoryRequest(store_id=store_id, requested_by=actor_id, **body.model_dump())
    db.add(row)
    await db.flush()
    record_event(
        db,
        action="category.request",
        outcome="SUCCESS",
        target_type="category_request",
        target_id=row.id,
        actor_user_id=actor_id,
        store_id=store_id,
        request_id=key,
        facts={"name": row.name},
    )
    return CategoryRequestView.model_validate(row)


@router.post(staff, status_code=201)
async def request_category(
    store_id: UUID, body: CategorySubmission, actor: Actor, db: Db, key: RequestId
) -> CategoryRequestView:
    await authorize(db, actor, store_id, PermissionCode.RECEIPT_SUBMIT)
    return await commit_command(
        db,
        actor.user_id,
        key,
        f"category:request:{store_id}",
        body,
        CategoryRequestView,
        lambda: submit(db, store_id, actor.user_id, key, body),
    )


async def queue(db, store_id, owner, after, limit):
    q = select(CategoryRequest).where(CategoryRequest.store_id == store_id)
    if owner:
        q = q.where(CategoryRequest.requested_by == owner)
    if after:
        q = q.where(CategoryRequest.id > after)
    rows = list(await db.scalars(q.order_by(CategoryRequest.id).limit(limit + 1)))
    return CategoryQueue(
        items=[CategoryRequestView.model_validate(r) for r in rows[:limit]],
        next_after=rows[limit - 1].id if len(rows) > limit else None,
    )


@router.get(staff)
async def my_requests(
    store_id: UUID,
    actor: Actor,
    db: Db,
    after: UUID | None = None,
    limit: Annotated[int, Query(ge=1, le=100)] = 25,
) -> CategoryQueue:
    await authorize(db, actor, store_id, PermissionCode.RECEIPT_SUBMIT)
    return await queue(db, store_id, actor.user_id, after, limit)


@router.get(requests)
async def manager_requests(
    store_id: UUID,
    actor: Actor,
    db: Db,
    after: UUID | None = None,
    limit: Annotated[int, Query(ge=1, le=100)] = 25,
) -> CategoryQueue:
    await authorize(db, actor, store_id, PermissionCode.PRODUCT_APPROVE)
    return await queue(db, store_id, None, after, limit)


async def decide(db, store_id, actor_id, key, request_id, body):
    await db.execute(text("SELECT pg_advisory_xact_lock(746219133)"))
    row = await db.scalar(
        select(CategoryRequest)
        .where(CategoryRequest.id == request_id, CategoryRequest.store_id == store_id)
        .with_for_update()
    )
    if not row:
        raise CommandProblem(404, "CATEGORY_REQUEST_NOT_FOUND")
    if row.status != "PENDING" or row.requested_by == actor_id:
        raise CommandProblem(409, "CATEGORY_REQUEST_CANNOT_BE_DECIDED")
    if body.outcome == "APPROVED":
        # Link a category already created by another Manager rather than duplicate it.
        existing = next(
            (
                r
                for r in await all_categories(db)
                if r.is_active
                and normalize(r.name) == normalize(row.name)
                and r.parent_id == row.parent_id
            ),
            None,
        )
        if existing:
            row.category_id = existing.id
        else:
            result = await write_category(
                db,
                store_id,
                actor_id,
                key,
                CategoryInput(
                    name=row.name,
                    parent_id=row.parent_id,
                    food=body.food,
                    expiry_required=body.expiry_required,
                    min_shelf_life_days=body.min_shelf_life_days,
                    reason=body.reason,
                ),
            )
            row.category_id = result.id
    row.status = body.outcome
    row.decided_by = actor_id
    row.decision_reason = body.reason
    row.decided_at = datetime.now(UTC)
    await db.flush()
    record_event(
        db,
        action="category.request." + body.outcome.lower(),
        outcome="SUCCESS",
        target_type="category_request",
        target_id=row.id,
        actor_user_id=actor_id,
        store_id=store_id,
        request_id=key,
        facts={"reason": body.reason},
    )
    return CategoryRequestView.model_validate(row)


@router.post(requests + "/{request_id}/decision")
async def review_category(
    store_id: UUID, request_id: UUID, body: CategoryDecision, actor: Actor, db: Db, key: RequestId
) -> CategoryRequestView:
    await authorize(db, actor, store_id, PermissionCode.PRODUCT_APPROVE)
    return await commit_command(
        db,
        actor.user_id,
        key,
        f"category:decision:{store_id}:{request_id}",
        body,
        CategoryRequestView,
        lambda: decide(db, store_id, actor.user_id, key, request_id, body),
    )


@router.get("/staff/stores/{store_id}/receiving/category-suggestions")
async def suggest_categories(
    store_id: UUID, actor: Actor, db: Db, q: Annotated[str, Query(max_length=200)] = ""
) -> list[ReceivingChoice]:
    await authorize(db, actor, store_id, PermissionCode.RECEIPT_SUBMIT)
    words = set(re.findall(r"[a-z0-9]+", q.lower()))
    aliases = {
        "CAT_ADHESIVES": {"glue", "adhesive", "fevicol", "paste"},
        "CAT_STATIONERY": {"pen", "pencil", "notebook", "eraser", "ruler", "stationery", "glue"},
        "CAT_PERSONAL": {"shampoo", "soap", "toothpaste", "conditioner", "deodorant"},
        "CAT_DAIRY": {"milk", "cheese", "curd", "yogurt", "bread", "butter"},
        "CAT_PRODUCE": {"banana", "apple", "carrot", "tomato", "potato", "onion"},
        "CAT_STAPLES": {"rice", "atta", "flour", "dal", "lentil", "spice", "oil"},
        "CAT_SNACKS": {"biscuit", "chips", "cookie", "cashew", "almond"},
        "CAT_SPREADS": {"tea", "coffee", "juice", "jam", "spread", "nutella"},
        "CAT_HOME": {"cleaner", "detergent", "mop", "broom", "utensil"},
    }
    categories = {r.id: r for r in await all_categories(db) if r.is_active}
    ranked = []
    for r in categories.values():
        match = words & aliases.get(r.code, set())
        exact = words & set(re.findall(r"[a-z0-9]+", r.name.lower())) - {"and", "the", "of"}
        score = 3 * len(match) + len(exact) + (1 if r.parent_id and (match or exact) else 0)
        if score:
            parent = categories.get(r.parent_id)
            ranked.append(
                (
                    score,
                    ReceivingChoice(
                        id=r.id,
                        label=r.name,
                        detail=(parent.name + " / " if parent else "")
                        + "Suggested by product name",
                    ),
                )
            )
    return [r for _, r in sorted(ranked, key=lambda t: (-t[0], t[1].label))[:5]]


class PresentationClaim(BaseModel):
    expected_revision: int
    icon_key: IconKey | None
    display_order: int | None
    image_action: Literal["keep", "replace", "remove"]
    checksum: str | None
    reason: Reason


def normalize_category_image(content_type: str, raw: bytes) -> bytes:
    formats = {"image/png": "PNG", "image/jpeg": "JPEG", "image/webp": "WEBP"}
    if content_type not in formats:
        raise CommandProblem(422, "CATEGORY_IMAGE_FORMAT_UNSUPPORTED")
    if not raw or len(raw) > MAX_CATEGORY_IMAGE:
        raise CommandProblem(413, "CATEGORY_IMAGE_SIZE_INVALID")
    try:
        with Image.open(BytesIO(raw), formats=[formats[content_type]]) as source:
            if source.width > 4096 or source.height > 4096 or getattr(source, "is_animated", False):
                raise ValueError("Unsupported image dimensions")
            clean = ImageOps.exif_transpose(source).convert("RGBA")
            clean.thumbnail((768, 768), Image.Resampling.LANCZOS)
            # Re-encode to strip source metadata, preserve genuine alpha.
            output = BytesIO()
            Image.frombytes("RGBA", clean.size, clean.tobytes()).save(
                output, "WEBP", quality=88, method=4
            )
            data = output.getvalue()
    except (Image.DecompressionBombError, OSError, ValueError, SyntaxError):
        raise CommandProblem(422, "CATEGORY_IMAGE_INVALID") from None
    if len(data) > MAX_CATEGORY_IMAGE:
        raise CommandProblem(413, "CATEGORY_IMAGE_SIZE_INVALID")
    return data


def category_object_key(category_id: UUID, checksum: str) -> str:
    return f"private/category-media/{category_id}/{checksum}.webp"


async def category_image(row: Category) -> Response:
    checksum = row.image_checksum
    if not checksum or not re.fullmatch(r"[a-f0-9]{64}", checksum):
        raise CommandProblem(404, "CATEGORY_IMAGE_NOT_FOUND")
    try:
        raw = await to_thread(_get_object, category_object_key(row.id, checksum))
    except (BotoCoreError, ClientError):
        raise CommandProblem(503, "CATEGORY_IMAGE_STORAGE_UNAVAILABLE") from None
    if len(raw) > MAX_CATEGORY_IMAGE or sha256(raw).hexdigest() != checksum:
        raise CommandProblem(503, "CATEGORY_IMAGE_INTEGRITY_ERROR")
    return Response(
        raw,
        media_type="image/webp",
        headers={"Cache-Control": "no-store", "X-Content-Type-Options": "nosniff"},
    )


@router.put(manager + "/{category_id}/presentation")
async def update_presentation(
    store_id: UUID,
    category_id: UUID,
    actor: Actor,
    db: Db,
    key: RequestId,
    expected_revision: Annotated[int, Form(ge=0)],
    reason: Annotated[str, Form(min_length=3, max_length=500)],
    image_action: Annotated[Literal["keep", "replace", "remove"], Form()] = "keep",
    icon_key: Annotated[IconKey | None, Form()] = None,
    display_order: Annotated[int | None, Form(ge=0, le=10000)] = None,
    file: Annotated[UploadFile | None, File()] = None,
) -> CategoryView:
    await authorize(db, actor, store_id, PermissionCode.PRODUCT_APPROVE)
    data = None
    if file is not None:
        try:
            if image_action != "replace":
                raise CommandProblem(422, "CATEGORY_IMAGE_ACTION_INVALID")
            raw = await file.read(MAX_CATEGORY_IMAGE + 1)
            data = await to_thread(normalize_category_image, file.content_type or "", raw)
        finally:
            await file.close()
    elif image_action == "replace":
        raise CommandProblem(422, "CATEGORY_IMAGE_REQUIRED")
    checksum = sha256(data).hexdigest() if data is not None else None
    body = PresentationClaim(
        expected_revision=expected_revision,
        reason=reason,
        image_action=image_action,
        icon_key=icon_key,
        display_order=display_order,
        checksum=checksum,
    )

    async def execute():
        row = await db.get(Category, category_id, with_for_update=True)
        if row is None:
            raise CommandProblem(404, "CATEGORY_NOT_FOUND")
        if row.presentation_revision != expected_revision:
            raise CommandProblem(409, "REVISION_CONFLICT")
        if data is not None and checksum is not None:
            try:
                await to_thread(
                    _private_put, category_object_key(category_id, checksum), "image/webp", data
                )
            except (BotoCoreError, ClientError):
                raise CommandProblem(503, "CATEGORY_IMAGE_STORAGE_UNAVAILABLE") from None
            row.image_checksum = checksum
        elif image_action == "remove":
            row.image_checksum = None
        row.icon_key = icon_key
        row.display_order = display_order
        row.presentation_revision += 1
        record_event(
            db,
            action="category.presentation",
            outcome="SUCCESS",
            target_type="category",
            target_id=row.id,
            actor_user_id=actor.user_id,
            store_id=store_id,
            request_id=key,
            facts={
                "reason": body.reason,
                "image_action": image_action,
                "icon_key": icon_key or "automatic",
                "display_order": str(display_order),
                "revision": str(row.presentation_revision),
            },
        )
        await db.flush()
        return await view(db, row)

    return await commit_command(
        db,
        actor.user_id,
        key,
        f"category:presentation:{store_id}:{category_id}",
        body,
        CategoryView,
        execute,
    )


@router.get(manager + "/{category_id}/image", response_class=Response)
async def manager_category_image(
    store_id: UUID, category_id: UUID, actor: Actor, db: Db
) -> Response:
    await authorize(db, actor, store_id, PermissionCode.PRODUCT_APPROVE)
    row = await db.get(Category, category_id)
    if row is None:
        raise CommandProblem(404, "CATEGORY_NOT_FOUND")
    return await category_image(row)


@router.get("/catalogue/categories/{category_id}/image/{checksum}", response_class=Response)
async def public_category_image(category_id: UUID, checksum: str, db: Db) -> Response:
    row = await db.get(Category, category_id)
    if row is None or not row.is_active or row.image_checksum != checksum:
        raise CommandProblem(404, "CATEGORY_IMAGE_NOT_FOUND")
    return await category_image(row)
