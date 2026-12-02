"""Carga idempotente na bronze (copiado de ingestoes/_template).

carregar_particao() sobrescreve a partição da data de referência: rodar de novo a mesma
data SUBSTITUI os dados, nunca duplica. Também preenche as colunas da plataforma.
"""

from __future__ import annotations

import logging
import os
import uuid
from datetime import UTC, date, datetime, timedelta
from zoneinfo import ZoneInfo

log = logging.getLogger(__name__)

FUSO = ZoneInfo("America/Sao_Paulo")


def data_referencia(dias_atras_padrao: int = 0) -> date:
    """DATA_REFERENCIA (AAAA-MM-DD) vinda de quem executa; sem ela, hoje - N dias (fuso SP)."""
    valor = os.environ.get("DATA_REFERENCIA", "").strip()
    if valor:
        return date.fromisoformat(valor)
    return datetime.now(FUSO).date() - timedelta(days=dias_atras_padrao)


def metadados(data_ref: date) -> dict[str, str]:
    """Colunas da plataforma, iguais para todas as linhas de uma execução."""
    return {
        "_data_referencia": data_ref.isoformat(),
        "_execucao_id": os.environ.get("CLOUD_RUN_EXECUTION") or f"local-{uuid.uuid4()}",
        "_versao": os.environ.get("VERSAO", "local"),
        "_ingerido_em": datetime.now(UTC).isoformat(),
    }


def carregar_particao(
    projeto: str, dataset: str, tabela: str, linhas: list[dict], data_ref: date
) -> int:
    """Substitui a partição `data_ref` da tabela pelas `linhas` (com as colunas da plataforma)."""
    from google.cloud import bigquery

    cliente = bigquery.Client(project=projeto)
    tabela_id = f"{projeto}.{dataset}.{tabela}"
    meta = metadados(data_ref)

    if not linhas:
        # Nada na fonte para a data: ainda assim limpa a partição (idempotência).
        cliente.query(
            f"DELETE FROM `{tabela_id}` WHERE _data_referencia = @d",
            job_config=bigquery.QueryJobConfig(
                query_parameters=[bigquery.ScalarQueryParameter("d", "DATE", data_ref)]
            ),
        ).result()
        log.info("%s: partição %s limpa (0 linhas)", tabela_id, data_ref)
        return 0

    schema = cliente.get_table(tabela_id).schema
    destino = f"{tabela_id}${data_ref:%Y%m%d}"
    job = cliente.load_table_from_json(
        [{**linha, **meta} for linha in linhas],
        destino,
        job_config=bigquery.LoadJobConfig(
            schema=schema,
            write_disposition=bigquery.WriteDisposition.WRITE_TRUNCATE,
            source_format=bigquery.SourceFormat.NEWLINE_DELIMITED_JSON,
        ),
    )
    job.result()
    log.info("%s: partição %s substituída por %s linhas", tabela_id, data_ref, len(linhas))
    return len(linhas)
