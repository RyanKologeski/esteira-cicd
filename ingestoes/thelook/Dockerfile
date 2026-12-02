# Build a partir da pasta da ingestão (o contexto é só ela):
#   docker build --build-arg VERSAO=<sha> -t <nome> ingestoes/<nome>
# Ajuste à vontade (driver de banco, pacotes do sistema...), mantendo o ARG/ENV VERSAO.
FROM python:3.13-slim

ARG VERSAO=local
ENV PYTHONDONTWRITEBYTECODE=1 \
    PYTHONUNBUFFERED=1 \
    PIP_NO_CACHE_DIR=1 \
    VERSAO=${VERSAO}

WORKDIR /app

COPY requirements.txt .
RUN pip install -r requirements.txt

COPY . .

RUN useradd --create-home --uid 10001 job
USER job

CMD ["python", "extrair_pedidos.py"]
