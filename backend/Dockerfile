FROM python:3.12-slim

ENV PYTHONDONTWRITEBYTECODE=1 \
    PYTHONUNBUFFERED=1 \
    PIP_NO_CACHE_DIR=1

WORKDIR /app

RUN apt-get update && apt-get install -y --no-install-recommends build-essential curl && rm -rf /var/lib/apt/lists/*

RUN groupadd --gid 10001 whitecloud && useradd --uid 10001 --gid 10001 --create-home whitecloud

COPY --chown=whitecloud:whitecloud pyproject.toml ./
COPY --chown=whitecloud:whitecloud app ./app
COPY --chown=whitecloud:whitecloud alembic ./alembic
COPY --chown=whitecloud:whitecloud alembic.ini ./

RUN pip install --upgrade pip && pip install -e ".[dev]"

RUN chown -R whitecloud:whitecloud /app

USER whitecloud

EXPOSE 8000

CMD ["uvicorn", "app.main:app", "--host", "0.0.0.0", "--port", "8000"]