import ast
import re
from pathlib import Path

from httpx import ASGITransport, AsyncClient

from app.main import app


async def test_normal_api_excludes_every_acceptance_control(monkeypatch):
    controls = set()
    for file in Path(__file__).parent.glob("*_live_fixture.py"):
        syntax = ast.parse(file.read_text(encoding="utf-8"))
        for node in ast.walk(syntax):
            if not isinstance(node, ast.Constant) or not isinstance(node.value, str):
                continue
            if re.match(r"^/__\w+__/", node.value):
                controls.add(re.sub(r"\{[^}]+\}", "acceptance-reference", node.value))
            if re.fullmatch(r"WHITE_CLOUD_\w+_E2E", node.value):
                monkeypatch.setenv(node.value, "true")
    assert {"/__customer_test__/completed", "/__scenario_n__/state"} <= controls
    monkeypatch.setenv("WHITE_CLOUD_SYSTEM_SCENARIO", "N")
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        for path in sorted(controls):
            for method in ("GET", "POST"):
                assert (await client.request(method, path)).status_code == 404, (method, path)
