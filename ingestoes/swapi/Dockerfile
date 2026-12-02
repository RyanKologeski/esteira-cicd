# Build a partir da raiz do repo: docker build -f ingestoes/swapi/Dockerfile .
FROM python:3.13-slim

ENV PYTHONDONTWRITEBYTECODE=1 \
    PYTHONUNBUFFERED=1 \
    PIP_NO_CACHE_DIR=1

WORKDIR /srv

COPY ingestoes/swapi/requirements.txt ingestoes/swapi/requirements.txt
RUN pip install -r ingestoes/swapi/requirements.txt

COPY ingestoes/__init__.py ingestoes/__init__.py
COPY ingestoes/swapi/ ingestoes/swapi/

RUN useradd --create-home --uid 10001 job
USER job

CMD ["python", "-m", "ingestoes.swapi.main"]
