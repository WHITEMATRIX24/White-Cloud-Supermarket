# API integration guide

The FastAPI contract covers 232 operations across 211 paths. Business routes use `/v1`. Health and readiness use unversioned paths. Store, role, and ownership checks are documented separately from bearer authentication. [OpenAPI snapshot](../../contracts/openapi/v1.json) · [Security and permissions matrix](../architecture/security-and-permissions.md)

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

Customer discovery uses `GET /v1/catalogue/categories` and `GET /v1/catalogue` with `store_id`, optional literal `q`, `category_id`, and `after`. Keep filters unchanged across pages. Active category ancestors lead to eligible descendants. An owned display name is read and saved with `GET` or `PUT /v1/customer/profile`. Writes require `expected_revision` and `Idempotency-Key`. Saved preferences are available at `GET /v1/customer/notification-preferences` and customer-visible transactional events at `GET /v1/customer/notifications`. Credit-note detail is order-owned at `GET /v1/orders/{order_id}/credit-notes/{credit_id}`. Render invoice and credit exports from returned immutable document fields.

The Flutter clients use Riverpod, GoRouter, Dio and secure storage. Keep API transport and session refresh in the data layer. UI components consume typed repositories. Treat route guards as presentation logic and keep backend authorization on every protected call. Staff can persist authorized intake drafts, count observations and native label photo captures with their original requester context. On reconnect, send the original command keys and payloads. A rejected or conflicting photo stays encrypted for review.

The Next.js Admin app uses App Router and TanStack Query. The browser signs in through `/api/admin/session` and sends approved operations through `/api/admin/operations`. FastAPI Staff tokens stay in the encrypted Redis record. The browser presents an opaque HttpOnly, SameSite=Strict session cookie and sends writes from the configured application origin. HTTPS cookies are Secure. Multiple Admin instances coordinate refresh through the same record. Queries include actor, store, resource and filter. Store changes remount the workspace and reset its active queries. The gateway uses the generated OpenAPI projection to accept the operation template and its declared parameters. [Admin runbook](../runbooks/admin-web.md)

Admin configuration routes under `/v1/admin` require Super Admin. Store dashboards and order, delivery, catalogue, cash, invoice, credit-note and outbox detail reads use their store-scoped backend permissions. The audit API uses cursor pagination and can filter by actor, store, action and request. Bounded registers show the latest records returned by each backend endpoint. Private media and printable documents use the same verified browser session as other operational reads. [Admin specification](admin-web-specification.md)

Staff enrollment gives the new employee a short-lived code. `POST /v1/staff/auth/enrollment` accepts it with the login and chosen password. The code cannot be used as a login password. Credential reset and access changes revoke existing Staff sessions in FastAPI. Store lifecycle writes require the current active state and a reason. Payment reconciliation requests perform provider checks and preserve the original capture and refund state until verified observations are applied. Operational report dates are inclusive in the selected store's time zone, and each response has a private cache policy. [Admin implementation report](admin-web-implementation-report.md)

The versioned OpenAPI JSON is the shared type generation source. Generate only the types and clients for implemented paths. Planned screens and actions are labeled in the specifications and must stay hidden or disabled until their contracts are implemented.

## Staff operational reads

| Read | Client behavior |
| --- | --- |
| `GET /v1/staff/auth/me` | Use the nested store code, name, timezone and operational flag on active grants. A global assignment can have a null store. |
| `GET /v1/staff/stores/{store_id}/receiving/options/{kind}` | Search active suppliers, active store bins, applicable versions, categories or tax classifications with `q`. Use the selected ID in the receipt or draft command. Version labels can include an exact store review outcome. |
| `GET /v1/staff/stores/{store_id}/receiving/receipts` and `GET /v1/staff/ingestion/drafts?store_id=…` | Show bounded latest receipts with current blocked units and the caller’s recent drafts with their submitted version review outcome. |
| `GET /v1/fulfilment/stores/{store_id}/pick-tasks/{task_id}` | Reload current order revision, allocation labels and published image reference, accepted scan custody, bag contents and safety status after opening work or reconnecting. Resolve a published image through `/v1/catalogue/media/{media_id}` with the same store. |
| `GET /v1/delivery/stores/{store_id}/tasks/{task_id}` and `GET /v1/delivery/stores/{store_id}/tasks/cash-settlements/me` | Show assigned Rider contact during an active attempt. Use the collection and proof states for separate controls. Cash history is limited to the authenticated Rider in that store. |
| `GET /v1/delivery/stores/{store_id}/tasks/return-bags/{label}` and `GET /v1/delivery/stores/{store_id}/tasks/{task_id}/returns` | The Receiver can look up a dispatched bag eligible for handoff and submit the observed quantities into a selected active bin. Manager review is a separate scoped read and decision. |
| `GET /v1/call-desk/stores/{store_id}/assisted/policy`, `/sessions` and `/sessions/{session_id}` | Display payment modes, order value limit and session lifetime. Monitor only the calling agent’s sessions and placed orders. Recover an unexpired editable session, then obtain a fresh quote before the customer confirms. |
