FROM python:3.12-slim-trixie AS base

ENV PYTHONDONTWRITEBYTECODE=1 \
    PYTHONUNBUFFERED=1 \
    PIP_NO_CACHE_DIR=1

WORKDIR /app

RUN apt-get update \
    && apt-get upgrade -y \
    && rm -rf /var/lib/apt/lists/*
RUN python -m pip install --upgrade "pip>=26.2,<27"

FROM base AS dependencies

RUN apt-get update \
    && apt-get install -y --no-install-recommends build-essential \
    && rm -rf /var/lib/apt/lists/*
COPY pyproject.toml ./
COPY app ./app
RUN python -m venv --without-pip /opt/whitecloud \
    && python -m pip --python /opt/whitecloud install -e ".[dev]"

FROM base AS runtime

ENV PATH="/opt/whitecloud/bin:${PATH}"

RUN groupadd --gid 10001 whitecloud && useradd --uid 10001 --gid 10001 --create-home whitecloud

COPY --from=dependencies /opt/whitecloud /opt/whitecloud
COPY pyproject.toml alembic.ini ./
COPY app ./app
COPY alembic ./alembic

USER whitecloud

RUN OMP_NUM_THREADS=1 python -c "from rembg import new_session; new_session('u2netp')"

EXPOSE 8000

CMD ["uvicorn", "app.main:app", "--host", "0.0.0.0", "--port", "8000"]
