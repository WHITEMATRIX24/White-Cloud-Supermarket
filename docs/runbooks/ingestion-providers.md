# Ingestion provider configuration

Barcode lookup runs with internal catalogue and authorized database supplier feeds by default. An empty `INGESTION_BARCODE_PROVIDERS` list disables external lookups. The extractor interface has no live adapter enabled. Tests use deterministic in-process adapters.

For an external provider, use an HTTPS gateway under the operator’s control that implements the following contract. Connect the gateway to GS1, an open provider or another licensed provider only after confirming the agreement permits lookup, attribution, cached results and retention of normalized provenance. Brand-specific external clients belong behind these gateways.

| Setting | Purpose |
|---|---|
| `name`, `group`, `endpoint` | Stable adapter name, `GS1`/`OPEN`/`LICENSED`, and HTTPS gateway URL. |
| `enabled`, `authorized` | Both need to be true. The operator authorizes the source and its terms. |
| `token` | Bearer credential supplied through deployment secret settings. GS1 and licensed integrations also require a nonempty token. |
| `trusted` | Allows an attributed candidate to participate in Tier 2 only when required product fields also match physical evidence confirmed by a Receiver. |
| `ttl_seconds`, `timeout_seconds` | Cache TTL and bounded adapter timeout. Transient failures and timeouts get one retry. |
| `allow_raw_reference` | Retain an opaque provider reference only when permitted. The API does not store raw HTTP response bodies. |

The gateway receives a POST with `scheme` and `barcode`. It returns `404` for no match, or an object with `fields` containing field/value suggestions and optional confidence as an integer from 0 to 100. Optional `source_reference` and `raw_reference` are opaque references. Unsupported payloads produce a controlled provider error. Credentials and gate configuration stay out of lookup responses.

For supplier feeds, import reviewed rows to `ingestion_supplier_catalogue` with the active supplier and store, normalized barcode, purchase reference and attributed product fields. Set authorization only after the feed’s origin is verified. Receiving validates recognized references against both supplier and SKU; an unknown reference remains a manual check. Supplier status and an invoice image alone do not establish authenticity.

From the repository root, run the full suite with the dedicated test Compose project. It uses the locally built API image with a separate PostgreSQL database, Redis instance and private network. The suite rejects integration settings outside those test service addresses. PostgreSQL fixtures create temporary schemas inside the test database.

```powershell
docker compose -f docker-compose.test.yml run --rm test
```
