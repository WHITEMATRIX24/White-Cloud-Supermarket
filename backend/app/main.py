from asyncio import to_thread
from contextlib import asynccontextmanager

from fastapi import FastAPI, Request
from fastapi.exceptions import RequestValidationError
from fastapi.middleware.cors import CORSMiddleware
from fastapi.responses import JSONResponse

from app.api.router import api_router
from app.core.config import settings
from app.core.request_limits import RequestBodyLimit
from app.db.session import engine
from app.modules.identity.login_limits import login_redis
from app.modules.ingestion.evidence import ensure_local_bucket


@asynccontextmanager
async def lifespan(_: FastAPI):
    await to_thread(ensure_local_bucket)
    try:
        yield
    finally:
        await login_redis.aclose()
        await engine.dispose()


app = FastAPI(title=settings.app_name, version="0.1.0", lifespan=lifespan)
app.add_middleware(RequestBodyLimit, limit=9 * 1024 * 1024)
app.add_middleware(
    CORSMiddleware,
    allow_origins=settings.cors_origin_list,
    allow_credentials=True,
    allow_methods=["GET", "POST", "PUT", "PATCH", "DELETE", "OPTIONS"],
    allow_headers=["Authorization", "Content-Type", "Idempotency-Key", "X-Request-ID"],
)
app.include_router(api_router)


@app.exception_handler(RequestValidationError)
async def invalid_request(_: Request, error: RequestValidationError) -> JSONResponse:
    issues = []
    for issue in error.errors():
        location = issue["loc"]
        if issue["type"] == "extra_forbidden":
            location = location[:-1]
        issues.append({"loc": location, "msg": "Invalid request field", "type": issue["type"]})
    return JSONResponse({"detail": issues}, status_code=422)
