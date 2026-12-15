import asyncio
import random
from datetime import UTC, datetime, timedelta
from hashlib import sha256
from uuid import uuid4

import httpx
from sqlalchemy import case, delete, or_, select
from sqlalchemy.dialects.postgresql import insert

from app.core.config import settings
from app.modules.identity.models import User, UserRole
from app.modules.identity.staff_models import AuthSession
from app.modules.notifications.models import InboxNotice, PushDelivery, PushDevice
from app.modules.notifications.providers import NotificationFailure

TTL = timedelta(hours=24)
TITLES = {
    "ORDER_CONFIRMED": "Order confirmed",
    "ORDER_DISPATCHED": "Out for delivery",
    "ORDER_DELIVERED": "Order delivered",
    "DELIVERY_FAILED": "Delivery update",
    "ORDER_CANCELLED": "Order cancelled",
    "DELIVERY_RESCHEDULED": "Delivery rescheduled",
    "PAYMENT_PAID": "Payment received",
    "REFUND_INITIATED": "Refund initiated",
    "REFUND_SETTLED": "Refund completed",
    "INVOICE_AVAILABLE": "Invoice available",
    "SUPPORT_CASE_UPDATED": "Support case updated",
    "PICK_ASSIGNED": "Picking assignment",
    "DELIVERY_ASSIGNED": "Delivery assignment",
}


async def notice_allowed(db, notice):
    user = await db.get(User, notice.user_id)
    if not user or user.status != "ACTIVE" or user.account_type != notice.app:
        return False
    if notice.app == "CUSTOMER":
        return True
    role = {"PICK_ASSIGNED": "PICKER_PACKER", "DELIVERY_ASSIGNED": "RIDER"}.get(notice.event_type)
    if not role:
        return False
    return bool(
        await db.scalar(
            select(UserRole.id)
            .where(
                UserRole.user_id == notice.user_id,
                UserRole.store_id == notice.store_id,
                UserRole.role_code == role,
                UserRole.revoked_at.is_(None),
            )
            .limit(1)
        )
    )


async def current_assignment(db, notice):
    if notice.app == "CUSTOMER":
        return True
    if notice.event_type == "PICK_ASSIGNED":
        from app.modules.fulfilment.models import PickTask

        task = await db.get(PickTask, notice.resource_id)
        return bool(
            task
            and task.store_id == notice.store_id
            and task.picker_id == notice.user_id
            and task.state == "ASSIGNED"
        )
    if notice.event_type == "DELIVERY_ASSIGNED":
        from app.modules.delivery.models import DeliveryTask

        task = await db.get(DeliveryTask, notice.resource_id)
        return bool(
            task
            and task.store_id == notice.store_id
            and task.rider_id == notice.user_id
            and task.state == "ASSIGNED"
        )
    return False


async def register_device(db, actor, app, token):
    session = (
        await db.get(AuthSession, actor.session_id, with_for_update=True)
        if actor.session_id
        else None
    )
    at = datetime.now(UTC)
    if (
        not session
        or session.user_id != actor.user_id
        or session.revoked_at
        or session.expires_at <= at
    ):
        from app.core.problems import CommandProblem

        raise CommandProblem(401, "PUSH_SESSION_REQUIRED")
    digest = sha256(token.encode()).hexdigest()
    await db.execute(
        delete(PushDevice).where(
            PushDevice.session_id == session.id, PushDevice.token_hash != digest
        )
    )
    await db.execute(
        insert(PushDevice)
        .values(
            token_hash=digest,
            token=token,
            user_id=actor.user_id,
            session_id=session.id,
            app=app,
            updated_at=at,
        )
        .on_conflict_do_update(
            index_elements=[PushDevice.token_hash],
            set_={
                "token": token,
                "user_id": actor.user_id,
                "session_id": session.id,
                "app": app,
                "updated_at": case(
                    (PushDevice.session_id == session.id, PushDevice.updated_at), else_=at
                ),
            },
        )
    )


async def fanout(db, at, limit=100):
    notices = list(
        await db.scalars(
            select(InboxNotice)
            .where(InboxNotice.fanout_at.is_(None))
            .order_by(InboxNotice.created_at, InboxNotice.id)
            .limit(limit)
            .with_for_update(skip_locked=True)
        )
    )
    for notice in notices:
        notice.fanout_at = at
        if (
            notice.created_at < at - TTL
            or not await notice_allowed(db, notice)
            or not await current_assignment(db, notice)
        ):
            continue
        devices = list(
            await db.scalars(
                select(PushDevice)
                .join(AuthSession, AuthSession.id == PushDevice.session_id)
                .where(
                    PushDevice.user_id == notice.user_id,
                    PushDevice.app == notice.app,
                    AuthSession.user_id == notice.user_id,
                    AuthSession.revoked_at.is_(None),
                    AuthSession.expires_at > at,
                    PushDevice.updated_at <= notice.created_at,
                )
            )
        )
        for device in devices:
            await db.execute(
                insert(PushDelivery)
                .values(
                    id=uuid4(),
                    notice_id=notice.id,
                    token_hash=device.token_hash,
                    session_id=device.session_id,
                )
                .on_conflict_do_nothing(constraint="uq_push_delivery_target")
            )
    return len(notices)


def finish(job, at, state, code=None):
    job.state = state
    job.lease_id = None
    job.leased_until = None
    job.last_error = code
    job.finished_at = at if state != "PENDING" else None


async def claim(db, at):
    job = await db.scalar(
        select(PushDelivery)
        .where(
            or_(
                (PushDelivery.state == "PENDING") & (PushDelivery.next_at <= at),
                (PushDelivery.state == "LEASED") & (PushDelivery.leased_until <= at),
            )
        )
        .order_by(PushDelivery.next_at, PushDelivery.id)
        .limit(1)
        .with_for_update(skip_locked=True)
    )
    if job is None:
        return None, False
    # A worker crash after an external send is ambiguous: do not resend blindly.
    if job.state == "LEASED":
        finish(job, at, "FAILED", "PUSH_SUBMISSION_UNCERTAIN")
        return None, True
    notice = await db.get(InboxNotice, job.notice_id)
    device = await db.get(PushDevice, job.token_hash)
    session = await db.get(AuthSession, job.session_id)
    if (
        not notice
        or not device
        or not session
        or session.revoked_at
        or session.expires_at <= at
        or device.session_id != job.session_id
        or session.user_id != notice.user_id
        or device.user_id != notice.user_id
        or device.app != notice.app
        or notice.created_at < at - TTL
        or not await notice_allowed(db, notice)
        or not await current_assignment(db, notice)
    ):
        finish(job, at, "SKIPPED", "PUSH_TARGET_NO_LONGER_VALID")
        return None, True
    job.attempts += 1
    job.state = "LEASED"
    job.lease_id = uuid4()
    job.leased_until = at + timedelta(minutes=2)
    return (job.id, job.lease_id, device.token, notice.id), True


class LocalPush:
    async def send(self, token, notice_id):
        return "local:" + str(notice_id)


class FcmPush:
    def __init__(self):
        from google.auth.transport.requests import Request
        from google.oauth2 import service_account

        if not settings.firebase_project_id or not settings.firebase_credentials_file:
            raise RuntimeError("FCM project and credential path required")
        self.project = settings.firebase_project_id
        self.credentials = service_account.Credentials.from_service_account_file(
            settings.firebase_credentials_file,
            scopes=["https://www.googleapis.com/auth/firebase.messaging"],
        )
        self.request = Request()

    async def send(self, token, notice_id):
        try:
            if not self.credentials.valid:
                await asyncio.wait_for(
                    asyncio.to_thread(self.credentials.refresh, self.request), timeout=15
                )
        except Exception:
            raise NotificationFailure("FCM_AUTH_FAILED", retryable=True) from None
        # Generic lock-screen copy protects customers and staff on shared devices.
        try:
            async with httpx.AsyncClient(timeout=10, trust_env=False) as client:
                response = await client.post(
                    f"https://fcm.googleapis.com/v1/projects/{self.project}/messages:send",
                    headers={"Authorization": f"Bearer {self.credentials.token}"},
                    json={
                        "message": {
                            "fid": token,
                            "notification": {
                                "title": "White Cloud",
                                "body": "You have a new update. Open the app to view it.",
                            },
                            "data": {"notice_id": str(notice_id)},
                            "android": {
                                  "ttl": "3600s",
                                  "priority": "HIGH",
                                  "notification": {
                                      "tag": str(notice_id),
                                      "channel_id": "white_cloud_updates_v1",
                                      "sound": "default",
                                      "default_vibrate_timings": True,
                                  },
                              },
                        }
                    },
                )
        except (httpx.ConnectError, httpx.ConnectTimeout):
            raise NotificationFailure("FCM_CONNECTION_FAILED", retryable=True) from None
        except httpx.HTTPError:
            raise NotificationFailure("FCM_SUBMISSION_UNCERTAIN", retryable=False) from None
        try:
            payload = response.json()
        except ValueError:
            raise NotificationFailure("FCM_RESPONSE_UNVERIFIED", retryable=False) from None
        if not isinstance(payload, dict):
            raise NotificationFailure("FCM_RESPONSE_UNVERIFIED", retryable=False)
        if response.is_success and isinstance(payload.get("name"), str):
            return payload["name"][:256]
        details = payload.get("error", {}).get("details", [])
        if any(x.get("errorCode") == "UNREGISTERED" for x in details if isinstance(x, dict)):
            raise NotificationFailure("FCM_UNREGISTERED", retryable=False)
        if response.status_code in (429, 500, 503):
            failure = NotificationFailure("FCM_TEMPORARY_FAILURE", retryable=True)
            try:
                failure.retry_after = max(
                    60, min(3600, int(response.headers.get("Retry-After", "60")))
                )
            except ValueError:
                failure.retry_after = 60
            raise failure
        raise NotificationFailure("FCM_REJECTED", retryable=False)


async def deliver_push(sessions, provider, limit=25):
    at = datetime.now(UTC)
    async with sessions.begin() as db:
        await fanout(db, at)
    delivered = 0
    for _ in range(limit):
        async with sessions.begin() as db:
            work, available = await claim(db, datetime.now(UTC))
        if not available:
            break
        if work is None:
            continue
        job_id, lease, token, notice_id = work
        failure = None
        reference = None
        try:
            reference = await provider.send(token, notice_id)
        except NotificationFailure as error:
            failure = error
        async with sessions.begin() as db:
            job = await db.get(PushDelivery, job_id, with_for_update=True)
            if job.state != "LEASED" or job.lease_id != lease:
                continue
            at = datetime.now(UTC)
            if failure is None:
                job.provider_reference = reference
                finish(job, at, "ACCEPTED")
                delivered += 1
            elif failure.retryable and job.attempts < settings.notification_max_attempts:
                finish(job, at, "PENDING", failure.code)
                job.next_at = at + timedelta(
                    seconds=max(
                        getattr(failure, "retry_after", 0), 60 * 2 ** min(job.attempts - 1, 6)
                    )
                    + random.randint(0, 10)
                )
            else:
                finish(job, at, "FAILED", failure.code)
                if failure.code == "FCM_UNREGISTERED":
                    await db.execute(
                        delete(PushDevice).where(
                            PushDevice.token_hash == job.token_hash,
                            PushDevice.session_id == job.session_id,
                        )
                    )
    return delivered


def push_provider():
    if settings.notification_push_provider == "local" and settings.app_env in {"local", "test"}:
        return LocalPush()
    if settings.notification_push_provider == "fcm":
        return FcmPush()
    return None
