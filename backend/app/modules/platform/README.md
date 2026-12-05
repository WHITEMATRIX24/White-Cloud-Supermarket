# platform

Platform owns legal entities, stores, and delivery coverage. Other modules can resolve coverage with `resolve_service_area` using their current database session.

Apply the schema from the repository root with `docker compose exec api python -m alembic upgrade head`. The migration creates an empty coverage map. Each configured pincode requires an active service area, an active store mapping, and an active store and legal entity.

`GET /v1/serviceability?postal_code=560001` returns postcode coverage and the serving store and service-area IDs. The lowest numeric priority wins, with store and service-area codes breaking ties. Use `operational=true` to include operating status, closures and capacity availability. See the [delivery foundation contract](../../../../docs/database/delivery-foundation-implementation.md).

Run `docker compose -f docker-compose.test.yml run --rm test` from the repository root to include PostgreSQL migration and serviceability integration checks. Fixtures use temporary schemas in the dedicated test database.
