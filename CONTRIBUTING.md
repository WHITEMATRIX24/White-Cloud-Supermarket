# Contributing

1. Create a focused branch for one issue or feature.
2. Read the relevant module README and ADRs.
3. Define/confirm the API contract and data ownership before implementation.
4. Add or update migrations through Alembic; never edit production schema manually.
5. Add unit, integration and permission tests for the change.
6. Run backend checks with `ruff check .`, `ruff format --check .` and `pytest` from `backend/`.
7. Update API snapshots and generated clients when contracts change.
8. Keep `.env` and credentials out of Git.
9. Include migration, rollback and operational notes in the pull request.
