"""Ingestão SWAPI: /people e /planets -> bronze_swapi.pessoas / bronze_swapi.planetas.

Snapshot completo: cada DATA_REFERENCIA (padrão: hoje) guarda a foto da API naquele dia.
Rodar de novo a mesma data substitui a partição (idempotente).

Variáveis: PROJECT_ID, DATASET (plataforma), SWAPI_URL (manifesto),
DATA_REFERENCIA (opcional), DRY_RUN=true (só extrai, sem gravar).
"""

from __future__ import annotations

import logging
import os

from carga_bigquery import carregar_particao, data_referencia
from cliente import URL_BASE_PADRAO, buscar_todos, criar_sessao
from transformar import ENDPOINTS, para_linhas

logging.basicConfig(level=logging.INFO, format="%(levelname)s %(name)s %(message)s")
log = logging.getLogger("swapi")


def main() -> None:
    data_ref = data_referencia()
    dry_run = os.environ.get("DRY_RUN", "").lower() == "true"
    url_base = os.environ.get("SWAPI_URL", URL_BASE_PADRAO)
    log.info(
        "Início: data_referencia=%s versao=%s dry_run=%s",
        data_ref,
        os.environ.get("VERSAO", "local"),
        dry_run,
    )

    sessao = criar_sessao()
    for tabela, (endpoint, colunas) in ENDPOINTS.items():
        linhas = para_linhas(buscar_todos(sessao, endpoint, url_base), colunas)
        log.info("%s -> %s: %s registros", endpoint, tabela, len(linhas))
        if not dry_run:
            carregar_particao(
                os.environ["PROJECT_ID"], os.environ["DATASET"], tabela, linhas, data_ref
            )

    log.info("Fim")


if __name__ == "__main__":
    main()
