.PHONY: up down logs api-lint
up:
	docker compose up --build

down:
	docker compose down

logs:
	docker compose logs -f

api-lint:
	cd backend && ruff check . && ruff format --check .
