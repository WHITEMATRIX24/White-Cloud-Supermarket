from io import BytesIO

from starlette.responses import JSONResponse
from starlette.types import ASGIApp, Receive, Scope, Send


class RequestBodyLimit:
    """Bound incoming request bytes before the application parses a body."""

    def __init__(self, app: ASGIApp, *, limit: int) -> None:
        self.app = app
        self.limit = limit

    async def __call__(self, scope: Scope, receive: Receive, send: Send) -> None:
        if scope["type"] != "http" or scope["method"] not in {"POST", "PUT", "PATCH", "DELETE"}:
            await self.app(scope, receive, send)
            return

        async def reject() -> None:
            response = JSONResponse({"detail": "Request body is too large"}, status_code=413)
            await response(scope, receive, send)

        buffer = BytesIO()
        while True:
            message = await receive()
            if message["type"] == "http.disconnect":
                return
            body = message.get("body", b"")
            if buffer.tell() + len(body) > self.limit:
                await reject()
                return
            buffer.write(body)
            if not message.get("more_body", False):
                break

        buffered = buffer.getvalue()
        buffer.close()

        async def read_buffered():
            nonlocal buffered
            if buffered is None:
                return await receive()
            data, buffered = buffered, None
            return {"type": "http.request", "body": data, "more_body": False}

        await self.app(scope, read_buffered, send)
