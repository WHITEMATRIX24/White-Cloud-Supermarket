# API integration guide

The [OpenAPI snapshot](../../contracts/openapi/v1.json) is generated from the FastAPI application. It covers 173 operations across 164 paths. The API uses `/v1` for business routes and exposes unversioned health and readiness. The [security and permissions matrix](../architecture/security-and-permissions.md) defines scope that the OpenAPI bearer scheme does not encode.

## Shared client rules

Use the appropriate bearer token for protected requests. Restore one session at startup, coalesce refresh attempts, and clear tokens and scoped caches after revocation or refresh failure. Display the store selection and assignment context, and reset store-scoped state when the staff member changes stores.

Keep UUIDs opaque. Keep paise as integers until presentation. Render timestamp offsets using the relevant store or user timezone. Use the server's current state and expected revision before accepting money or changing custody. Attach a unique UUID idempotency key to the first attempt at a mutation. Reuse the key and identical payload on an uncertain network response. A new customer-confirmed action gets a new key.

Lists that expose a cursor use their documented `after` value. Loading another page keeps the filter and store fixed. An empty list is a valid result. A first-load failure offers retry. A stale revision or idempotency conflict requires a fresh read before retrying the user action. Business responses generally provide a structured `detail.code` and public reasons. Some generated validation and authentication models retain their FastAPI or identity defaults.

Keep PII and document payloads out of analytics and notification debug logging. Redirect to the hosted payment page with its original short-lived URL. After return to the app, read the order and payment state. Client callbacks, screenshots, and local scans cannot confirm payment or successful delivery.

## Contract map

| Client | Implemented source |
| --- | --- |
| Customer Flutter | Customer auth, owned addresses, public catalogue and media, cart and quote, owned order and payment resources, invoices, credit notes, support and preferences |
| Staff Flutter | Staff auth and MFA, store scope, ingestion and receiving, pick tasks and unpick, Rider deliveries and proof, call-desk lookup and assisted sessions |
| Next.js admin | Store configuration, permissions, operational reviews, monitoring and exceptions, refunds, support, invoices, approved media and dead-letter review |

See the [customer](customer-app-specification.md), [staff](staff-app-specification.md), and [admin](admin-web-specification.md) specifications for screen mapping and known contract boundaries.

## Frontend integration

The Flutter starters use Riverpod, GoRouter, Dio and secure storage. Keep API transport and session refresh in the shared data layer. UI components consume typed repositories. Treat route guards as presentation logic and keep backend authorization on every protected call. Persist only authorized offline ingestion drafts and count observations with their original revision and requester context. On reconnect, show per-item synchronization results and keep rejected or conflicting records available for review.

The Next.js starter uses App Router and TanStack Query. The client specification assigns White Cloud auth to server-side session handling and scoped API calls. An administrative gateway should keep refresh credentials on the server or in appropriately protected cookies. Browser caches must be keyed by actor, store, resource and filter. Evict store data when scope is changed or revoked. The current Next.js starter still includes example pages and mock data.

The versioned OpenAPI JSON is the shared type generation source. Generate only the types and clients for implemented paths. Planned screens and actions are labeled in the specifications and must stay hidden or disabled until their contracts are implemented.
