from httpx import ASGITransport, AsyncClient

from app.core.request_limits import RequestBodyLimit
from app.main import app


async def test_validation_returns_field_and_error_type_without_input_value() -> None:
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        response = await client.get("/v1/serviceability", params={"postal_code": "private-input"})

    assert response.status_code == 422
    assert response.json()["detail"][0]["loc"] == ["query", "postal_code"]
    assert "private-input" not in response.text


async def test_request_body_limit_counts_streamed_bytes() -> None:
    async def body():
        yield b"{}"
        yield b"\n"

    limited = RequestBodyLimit(app, limit=2)
    async with AsyncClient(transport=ASGITransport(app=limited), base_url="http://test") as client:
        path = "/v1/customer/auth/otp"
        assert (await client.post(path, content=body())).status_code == 413
        assert (await client.post(path, json={})).status_code == 422
