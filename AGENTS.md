# White Cloud AI Engineering Instructions

- Read `README.md`, `docs/architecture/OVERVIEW.md` and relevant ADRs before changing architecture.
- Follow the Workflow v2 specification supplied by the project owner as the functional baseline.
- Work one feature or vertical slice at a time; do not generate the entire product in one pass.
- Backend is a FastAPI modular monolith using SQLAlchemy 2, Alembic and PostgreSQL.
- Keep module ownership strict. Cross-module interaction goes through service interfaces/events, not direct repository/table access.
- PostgreSQL is authoritative for stock, reservations, orders and payments. Redis is never the stock authority.
- Inventory movements are append-only. Update ledger, lot allocation and counters atomically.
- Keep order, payment and reservation state machines separate. Only backend services may transition them.
- Enforce RBAC and store scope in backend dependencies/services. UI hiding is not security.
- All retryable writes require idempotency and tests.
- Offline staff capture does not change server stock until validated and synchronized.
- Preserve maker-checker separation for product and lot verification.
- Do not add Reviews & Feedback to MVP; it is deferred.
- Do not add new infrastructure without a documented reason and an ADR for material changes.
- Do not claim tests pass unless they have been executed.
