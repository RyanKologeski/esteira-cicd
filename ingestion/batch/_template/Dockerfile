# Template da imagem de uma ingestão. Ajuste à vontade (driver de banco,
# pacotes do sistema...), mantendo ARG/ENV VERSAO, o usuário sem root e o CMD que termina.
# O contexto do build é só esta pasta:
#   docker build --build-arg VERSAO=<sha> -t conector-<fonte> ingestion/batch/<marca>/<fonte>
FROM python:3.12-slim

ARG VERSAO=local
ENV PYTHONDONTWRITEBYTECODE=1 \
    PYTHONUNBUFFERED=1 \
    PIP_NO_CACHE_DIR=1 \
    PIP_DISABLE_PIP_VERSION_CHECK=1 \
    VERSAO=${VERSAO}

WORKDIR /app

COPY requirements.txt .
RUN pip install -r requirements.txt

COPY . .

RUN useradd --create-home --uid 10001 app
USER app

# Roda a extração e termina: 0 = sucesso, outro código = falha.
CMD ["python", "main.py"]
