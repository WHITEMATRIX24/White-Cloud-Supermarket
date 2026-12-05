from hashlib import sha256
from hmac import digest

from redis.asyncio import Redis

from app.core.config import settings

WINDOW_SECONDS = 300
_INCREMENT = """
local count = redis.call('INCR', KEYS[1])
if count == 1 then
    redis.call('EXPIRE', KEYS[1], ARGV[1])
end
return count
"""

login_redis = Redis.from_url(settings.redis_url)


async def login_attempt_allowed(client: Redis, source: str, login_name: str) -> bool:
    return await allow_attempts(
        client, "staff-login", (("source", source, 60), ("account", login_name, 10)), WINDOW_SECONDS
    )


async def allow_attempts(
    client: Redis, namespace: str, limits: tuple[tuple[str, str, int], ...], window_seconds: int
) -> bool:
    secret = settings.secret_key.encode()
    for scope, value, maximum in limits:
        key_hash = digest(secret, value.encode(), sha256).hex()
        key = f"white-cloud:{namespace}:{scope}:{key_hash}"
        count = await client.eval(_INCREMENT, 1, key, window_seconds)
        if count > maximum:
            return False
    return True
