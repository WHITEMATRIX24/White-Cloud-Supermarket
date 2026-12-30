from types import SimpleNamespace
from unittest.mock import AsyncMock
from uuid import uuid4

import pytest

from app.modules.customer_support.service import support_update
from app.modules.notifications.events import CUSTOMER_PUSH_EVENTS, enqueue
from app.modules.notifications.push import PHONE_HINTS, FcmPush, phone_copy


@pytest.mark.asyncio
async def test_phone_notification_includes_copy_and_only_an_opaque_id(monkeypatch):
    sender = object.__new__(FcmPush)
    sender.project = "test"
    sender.credentials = SimpleNamespace(valid=True, token="fixture")
    response = SimpleNamespace(is_success=True, json=lambda: {"name": "sent"})
    post = AsyncMock(return_value=response)
    monkeypatch.setattr("httpx.AsyncClient.post", post)
    notice_id = uuid4()
    assert await sender.send("test-device", notice_id, "SUPPORT_REPLY_NEEDED") == "sent"
    message = post.await_args.kwargs["json"]["message"]
    assert message["notification"]["title"] == "Support needs your reply"
    assert "chat" in message["notification"]["body"]
    assert message["data"] == {"notice_id": str(notice_id)}


def test_customer_alerts_use_only_fixed_public_copy():
    assert CUSTOMER_PUSH_EVENTS <= PHONE_HINTS.keys()
    for event in PHONE_HINTS:
        copy = phone_copy(event)
        assert copy["title"] != "White Cloud" and copy["body"]
    assert "private text" not in str(phone_copy("private text"))
    assert phone_copy("SUPPORT_REPLY") != phone_copy("SUPPORT_REPLY_NEEDED")


def test_support_inbox_keeps_case_link_and_original_outbox_event():
    case_id = uuid4()
    rows = []
    enqueue(
        SimpleNamespace(add=rows.append),
        aggregate_type="support_case",
        aggregate_id=case_id,
        version=5,
        event_type="SUPPORT_CASE_UPDATED",
        customer=uuid4(),
        store=uuid4(),
        public_ref="WC-123",
        support_update=support_update("UNDER_REVIEW", "UNDER_REVIEW", "CASE_MESSAGE_ADDED"),
    )
    outbox, notice = rows
    assert outbox.event_type == "SUPPORT_CASE_UPDATED"
    assert notice.event_type == "SUPPORT_REPLY"
    assert notice.resource_id == case_id
    assert notice.source_key == f"support_case:{case_id}:5:SUPPORT_CASE_UPDATED"


def test_return_and_payout_do_not_look_like_replies():
    state = "UNDER_REVIEW"
    assert support_update(state, state, "CUSTOMER_RETURN_RECEIVED") == "SUPPORT_RETURN_RECEIVED"
    assert support_update(state, state, "OFFLINE_PAYOUT_RECORDED") == "SUPPORT_PAYOUT_RECORDED"
    assert support_update(state, "RESOLVED", "private text") == "SUPPORT_RESOLVED"
    assert support_update(state, state, "private text") == "SUPPORT_CASE_UPDATED"
