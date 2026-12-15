import logging
from asyncio import to_thread
from contextlib import closing
from enum import StrEnum
from hashlib import sha256
from io import BytesIO
from struct import error as StructError
from uuid import UUID

import boto3
from botocore.config import Config
from botocore.exceptions import BotoCoreError, ClientError
from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession

from app.core.config import settings
from app.core.problems import CommandProblem
from app.modules.ingestion.evidence_models import EvidenceBundle, EvidenceBundleItem, EvidenceObject

MAX_EVIDENCE_BYTES = 8 * 1024 * 1024
logger = logging.getLogger(__name__)


class EvidenceCategory(StrEnum):
    LABEL = "LABEL"
    PRODUCT_IMAGE = "PRODUCT_IMAGE"
    PRODUCT = "PRODUCT"
    LOT = "LOT"
    INVOICE = "INVOICE"
    FRONT = "FRONT"
    BACK = "BACK"
    INGREDIENTS = "INGREDIENTS"
    NUTRITION = "NUTRITION"
    ALLERGEN = "ALLERGEN"
    REGULATORY = "REGULATORY"
    BATCH_MANUFACTURE = "BATCH_MANUFACTURE"
    EXPIRY = "EXPIRY"
    PRINTED_MRP = "PRINTED_MRP"
    PURCHASE = "PURCHASE"


_EVIDENCE_EQUIVALENTS = {
    EvidenceCategory.LABEL: {EvidenceCategory.LABEL, EvidenceCategory.BACK},
    EvidenceCategory.PRODUCT_IMAGE: {EvidenceCategory.PRODUCT_IMAGE, EvidenceCategory.FRONT},
    EvidenceCategory.LOT: {EvidenceCategory.LOT, EvidenceCategory.BATCH_MANUFACTURE},
}


async def evidence_in_store(db: AsyncSession, store_id: UUID, evidence_id: UUID) -> bool:
    return (
        await db.scalar(
            select(EvidenceObject.id).where(
                EvidenceObject.id == evidence_id, EvidenceObject.store_id == store_id
            )
        )
        is not None
    )


async def make_bundle(
    db: AsyncSession,
    store_id: UUID,
    evidence_ids: list[UUID],
    required: set[EvidenceCategory],
    *,
    previous_bundle_id: UUID | None = None,
) -> UUID:
    evidence = (
        await db.scalars(
            select(EvidenceObject).where(
                EvidenceObject.id.in_(evidence_ids), EvidenceObject.store_id == store_id
            )
        )
    ).all()
    categories = {item.category for item in evidence}
    if len(evidence) != len(evidence_ids) or any(
        not categories.intersection(_EVIDENCE_EQUIVALENTS.get(category, {category}))
        for category in required
    ):
        raise CommandProblem(422, "INVALID_EVIDENCE")
    if previous_bundle_id is not None:
        previous_ids = set(await bundle_evidence_ids(db, previous_bundle_id))
        qualifying = set().union(
            *(_EVIDENCE_EQUIVALENTS.get(category, {category}) for category in required)
        )
        if not any(
            item.id not in previous_ids and item.category in qualifying for item in evidence
        ):
            raise CommandProblem(422, "FRESH_VERIFICATION_EVIDENCE_REQUIRED")
    bundle = EvidenceBundle(store_id=store_id)
    db.add(bundle)
    await db.flush()
    db.add_all(
        EvidenceBundleItem(bundle_id=bundle.id, evidence_id=item.id, store_id=store_id)
        for item in evidence
    )
    await db.flush()
    return bundle.id


def _storage_client():
    return boto3.client(
        "s3",
        endpoint_url=settings.s3_endpoint_url,
        region_name=settings.s3_region,
        aws_access_key_id=settings.s3_access_key,
        aws_secret_access_key=settings.s3_secret_key,
        config=Config(
            signature_version="s3v4",
            connect_timeout=3,
            read_timeout=8,
            s3={"addressing_style": "path"},
        ),
    )


def _private_put(key: str, content_type: str, data: bytes) -> None:
    with closing(_storage_client()) as client:
        client.put_object(
            Bucket=settings.s3_bucket, Key=key, Body=data, ContentType=content_type, ACL="private"
        )


def ensure_local_bucket() -> None:
    """Create the local object bucket if missing so dev uploads succeed after volume resets."""
    if settings.app_env != "local":
        return
    try:
        with closing(_storage_client()) as client:
            try:
                client.head_bucket(Bucket=settings.s3_bucket)
            except ClientError:
                client.create_bucket(Bucket=settings.s3_bucket)
    except (BotoCoreError, ClientError):
        logger.warning("Unable to verify local S3 bucket %s on startup", settings.s3_bucket)


def _get_object(key: str) -> bytes:
    with closing(_storage_client()) as client:
        stream = client.get_object(Bucket=settings.s3_bucket, Key=key)["Body"]
        try:
            return stream.read(MAX_EVIDENCE_BYTES + 1)
        finally:
            stream.close()


def evidence_digest(category: EvidenceCategory, content_type: str, data: bytes) -> str:
    from PIL import Image
    from pypdf import PdfReader
    from pypdf.errors import PyPdfError

    if len(data) > MAX_EVIDENCE_BYTES:
        raise CommandProblem(413, "EVIDENCE_TOO_LARGE")
    try:
        if content_type in ("image/jpeg", "image/png"):
            fmt = "JPEG" if content_type == "image/jpeg" else "PNG"
            with Image.open(BytesIO(data), formats=[fmt]) as image:
                if image.width * image.height > 20_000_000 or getattr(image, "is_animated", False):
                    raise ValueError("Image dimensions or frames exceed limits")
                image.verify()
            with Image.open(BytesIO(data), formats=[fmt]) as image:
                image.load()
        elif content_type == "application/pdf" and category not in (
            EvidenceCategory.PRODUCT_IMAGE,
            EvidenceCategory.FRONT,
            EvidenceCategory.BACK,
        ):
            reader = PdfReader(BytesIO(data), strict=True, xref_stream_maximum_entries=100_000)
            if reader.is_encrypted or not 1 <= len(reader.pages) <= 100:
                raise ValueError("Encrypted or unsupported PDF")
        else:
            raise ValueError("Unsupported content type for this category")
    except (
        OSError,
        ValueError,
        SyntaxError,
        RecursionError,
        Image.DecompressionBombError,
        PyPdfError,
        StructError,
    ) as error:
        raise CommandProblem(422, "INVALID_EVIDENCE_FILE") from error
    return sha256(data).hexdigest()


async def upload(
    db: AsyncSession,
    evidence_id: UUID,
    store_id: UUID,
    actor_id: UUID,
    category: EvidenceCategory,
    content_type: str,
    checksum: str,
    data: bytes,
) -> EvidenceObject:
    key = f"private/evidence/{store_id}/{evidence_id}"
    try:
        await to_thread(_private_put, key, content_type, data)
    except (BotoCoreError, ClientError) as error:
        raise CommandProblem(503, "EVIDENCE_STORAGE_UNAVAILABLE") from error
    evidence = EvidenceObject(
        id=evidence_id,
        store_id=store_id,
        uploaded_by=actor_id,
        category=category,
        object_key=key,
        content_type=content_type,
        size_bytes=len(data),
        checksum_sha256=checksum,
    )
    db.add(evidence)
    await db.flush()
    return evidence


async def download(evidence: EvidenceObject) -> bytes:
    try:
        data = await to_thread(_get_object, evidence.object_key)
    except (BotoCoreError, ClientError) as error:
        raise CommandProblem(503, "EVIDENCE_STORAGE_UNAVAILABLE") from error
    if len(data) != evidence.size_bytes or sha256(data).hexdigest() != evidence.checksum_sha256:
        raise CommandProblem(503, "EVIDENCE_INTEGRITY_ERROR")
    return data


async def evidence_for_store(
    db: AsyncSession, store_id: UUID, evidence_id: UUID
) -> EvidenceObject | None:
    return await db.scalar(
        select(EvidenceObject).where(
            EvidenceObject.id == evidence_id, EvidenceObject.store_id == store_id
        )
    )


async def bundle_evidence_ids(db: AsyncSession, bundle_id: UUID) -> list[UUID]:
    return list(
        await db.scalars(
            select(EvidenceBundleItem.evidence_id)
            .where(EvidenceBundleItem.bundle_id == bundle_id)
            .order_by(EvidenceBundleItem.evidence_id)
        )
    )
