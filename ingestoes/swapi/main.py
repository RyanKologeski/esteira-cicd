"""Entrypoint do Cloud Run Job da ingestão SWAPI.

Variáveis de ambiente:
    PROJECT_ID   projeto do BigQuery
    DATASET      dataset de destino (swapi_<ambiente>)
    VERSAO       SHA do commit (injetado no deploy)
    SWAPI_URL    opcional, base da API (padrão https://swapi.dev/api)
    DRY_RUN      "true" para só buscar e transformar, sem gravar (uso local)
"""

from __future__ import annotations

import logging
import os
import time
import uuid
from datetime import UTC, datetime

from ingestoes.swapi.cliente import URL_BASE_PADRAO, buscar_todos, criar_sessao
from ingestoes.swapi.transformar import ENDPOINTS, Metadados, para_linhas

logging.basicConfig(level=logging.INFO, format="%(levelname)s %(name)s %(message)s")
log = logging.getLogger("swapi")

LOTE = 500


def gravar_bigquery(projeto: str, dataset: str, tabela: str, linhas: list[dict]) -> None:
    from google.cloud import bigquery

    cliente = bigquery.Client(project=projeto)
    tabela_id = f"{projeto}.{dataset}.{tabela}"
    for inicio in range(0, len(linhas), LOTE):
        lote = linhas[inicio : inicio + LOTE]
        for tentativa in range(1, 6):
            erros = cliente.insert_rows_json(tabela_id, lote)
            if not erros:
                break
            log.warning("%s: insert falhou (tentativa %s): %s", tabela_id, tentativa, erros[:3])
            time.sleep(5 * tentativa)
        else:
            raise RuntimeError(f"Falha ao inserir em {tabela_id}")
    log.info("%s: %s linhas inseridas", tabela_id, len(linhas))


def main() -> None:
    dry_run = os.environ.get("DRY_RUN", "").lower() == "true"
    url_base = os.environ.get("SWAPI_URL", URL_BASE_PADRAO)
    meta = Metadados(
        execucao_id=str(uuid.uuid4()),
        versao=os.environ.get("VERSAO", "local"),
        ingerido_em=datetime.now(UTC).isoformat(),
    )
    log.info("Início %s (versão %s, dry_run=%s)", meta.execucao_id, meta.versao, dry_run)

    sessao = criar_sessao()
    for tabela, (endpoint, colunas) in ENDPOINTS.items():
        registros = buscar_todos(sessao, endpoint, url_base)
        linhas = para_linhas(registros, colunas, meta)
        log.info("%s -> %s: %s registros", endpoint, tabela, len(linhas))
        if dry_run:
            continue
        gravar_bigquery(os.environ["PROJECT_ID"], os.environ["DATASET"], tabela, linhas)

    log.info("Ingestão %s concluída", meta.execucao_id)


if __name__ == "__main__":
    main()
