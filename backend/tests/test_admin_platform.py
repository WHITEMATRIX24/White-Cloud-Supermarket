from uuid import uuid4

from test_publication import Scenario, assert_problem
from test_publication import scenario as scenario


async def test_admin_platform_commands_are_audited_scoped_and_idempotent(scenario: Scenario):
    client = scenario.client
    stores = "/v1/admin/platform/stores"
    assert (await client.get(stores)).status_code == 403
    scenario.actor = scenario.admin
    entity_body = {
        "name": "Fixture Admin Entity",
        "code": "ADMIN-ENTITY",
        "reason": "Local test review",
    }
    key = str(uuid4())
    headers = {"Idempotency-Key": key}
    endpoint = "/v1/admin/platform/legal-entities"
    created = await client.post(endpoint, json=entity_body, headers=headers)
    assert created.status_code == 201, created.text
    replayed = await client.post(endpoint, json=entity_body, headers=headers)
    assert replayed.json() == created.json()
    assert_problem(
        await client.post(endpoint, json=entity_body | {"name": "Changed"}, headers=headers),
        409,
        "IDEMPOTENCY_CONFLICT",
    )
    response = await client.get("/v1/admin/audit-events", params={"request_id": key})
    assert response.status_code == 200, response.text
    event = response.json()["items"][0]
    assert event["target_id"] == created.json()["id"]
    assert "facts" not in event
    scenario.actor = scenario.checker
    assert (await client.get("/v1/admin/audit-events")).status_code == 403
    assert (
        await client.get(f"/v1/manager/stores/{scenario.other_store}/dashboard")
    ).status_code == 403
    result = await client.get(f"/v1/manager/stores/{scenario.store}/dashboard")
    assert result.status_code == 200, result.text
    assert result.json()["orders"] == 0
