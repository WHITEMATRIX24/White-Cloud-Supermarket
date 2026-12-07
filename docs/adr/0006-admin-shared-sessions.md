# ADR 0006 Admin shared sessions

Status: Accepted

Use the existing Redis infrastructure for short-lived Admin sessions across Next.js server instances. PostgreSQL and the FastAPI Staff identity service retain authority over accounts, MFA, grants, expiry and revocation.

The browser holds a random opaque identifier in an HttpOnly, SameSite=Strict cookie with Secure for HTTPS. Redis keys contain the identifier's hash. Token payloads are encrypted with AES-256-GCM under a server-only key and authenticated against the Redis key. The central TTL is capped at eight hours. Access revalidates the signed-in identity and current store permissions with FastAPI.

Refresh coordination swaps an exact encrypted record for a unique marker before calling the backend. The marker has no token. Only the process holding the current marker can publish the rotated record. A failed or indeterminate rotation invalidates that attempt and forces reauthentication, avoiding replay of a token that the provider might already have consumed. Logout deletes the shared entry and invalidates the upstream session where available. In-flight refresh cannot resurrect the deleted entry.

This uses the existing Redis system and adds no database migration. Runtime dependencies include a common encryption key, authenticated TLS to Redis for HTTPS runtimes and private scoped Redis access. Local acceptance verified restoration, concurrent refresh, logout and expiry across two independently running Next.js processes.
