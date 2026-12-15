"""Reopen the same pending registration, retaining its evidence and observations."""

from sqlalchemy import select, text

from app.core.problems import CommandProblem
from app.modules.catalogue.models import ProductVersion
from app.modules.ingestion.drafts import audit_draft, bump
from app.modules.ingestion.models import Draft


async def assert_pending_editable(db, version, store_id):
    allowed = await db.scalar(text("SELECT pending_catalogue_editable(:vid)"), {"vid": version.id})
    foreign_scope = await db.scalar(
        text("""
        SELECT EXISTS (
            SELECT 1 FROM product_version_origins WHERE product_version_id=:vid AND store_id<>:store
            UNION ALL SELECT 1 FROM lots WHERE product_version_id=:vid AND store_id<>:store
            UNION ALL SELECT 1 FROM ingestion_drafts
              WHERE (submitted_version_id=:vid OR candidate_version_id=:vid)
                AND store_id<>:store AND state IN ('SUBMITTED','REVIEW','CORRECTION','CAPTURE')
        )
    """),
        {"vid": version.id, "store": store_id},
    )
    if not allowed or foreign_scope:
        raise CommandProblem(
            409,
            "PENDING_CORRECTION_NOT_SAFE",
            "Product has approved, verified, shared, or commercial history",
        )


async def open_correction(db, decision):
    version = await db.get(ProductVersion, decision.product_version_id)
    latest = await db.scalar(
        select(ProductVersion.id)
        .where(ProductVersion.sku_id == version.sku_id)
        .order_by(ProductVersion.version.desc())
        .limit(1)
    )
    if latest != version.id:
        raise CommandProblem(409, "CORRECTION_REQUIRES_LATEST_VERSION")
    await assert_pending_editable(db, version, decision.store_id)
    source = await db.scalar(
        select(Draft)
        .where(
            Draft.store_id == decision.store_id,
            ((Draft.submitted_version_id == version.id) & (Draft.state == "SUBMITTED"))
            | (
                (Draft.candidate_version_id == version.id)
                & (Draft.correction_decision_id.is_not(None))
                & (Draft.state.in_(("CORRECTION", "REVIEW", "CAPTURE")))
            ),
        )
        .order_by(Draft.updated_at.desc(), Draft.id)
        .limit(1)
        .with_for_update()
    )
    if not source:
        raise CommandProblem(409, "RECEIVER_REGISTRATION_NOT_FOUND")
    if source.correction_decision_id == decision.id:
        return source
    bump(source)
    source.candidate_sku_id = version.sku_id
    source.candidate_version_id = version.id
    source.submitted_sku_id = None
    source.submitted_version_id = None
    source.submitted_at = None
    source.state = "CORRECTION"
    source.correction_decision_id = decision.id
    source.correction_reason = decision.reason
    audit_draft(
        db,
        source,
        decision.actor_user_id,
        decision.request_id,
        "correction-open",
        reason=decision.reason,
        version_id=str(version.id),
        decision_id=str(decision.id),
    )
    return source
