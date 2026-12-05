.PHONY: up down logs api-test api-lint
up:
	docker compose up --build

down:
	docker compose down

logs:
	docker compose logs -f

api-test:
	cd backend && pytest

api-lint:
	cd backend && ruff check . && ruff format --check .
