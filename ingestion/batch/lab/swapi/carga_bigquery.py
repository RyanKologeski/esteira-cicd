"""Carga idempotente na bronze (exemplo do template).

Copie e use, ou escreva a sua, desde que cumpra o contrato:

- **idempotente** (regra 5): rodar de novo não duplica linhas;
- **colunas técnicas** (regra 6): ``_ingested_at``,
  ``_source``, ``_ingestion_mode``, ``_batch_id``, ``_op`` e ``cod_empresa``.

``mesclar()`` grava as linhas numa tabela de staging (temporária, no mesmo
dataset) e faz um ``MERGE`` na tabela bronze pela ``chave``:

- ``chave`` com a versão do registro (ex.: ``["id", "updated_at"]``): cada
  versão nova entra uma vez e a bronze guarda o histórico; reexecutar o mesmo
  período não insere de novo o que já está lá;
- ``atualizar=True`` com só a chave de negócio (ex.: ``["id"]``): uma linha por
  registro, sobrescrita a cada carga (foto atual).

Os jobs do BigQuery levam os rótulos de custo (``plataforma.rotulos()``).
"""

from __future__ import annotations

import logging
import re
from collections.abc import Iterable, Mapping, Sequence
from datetime import UTC, datetime
from typing import Any

log = logging.getLogger(__name__)

_IDENTIFICADOR = re.compile(r"^[A-Za-z_][A-Za-z0-9_]*$")


def colunas_tecnicas(
    *, batch_id: str, marca: str, fonte: str, op: str | None = None, agora: datetime | None = None
) -> dict[str, Any]:
    """Colunas técnicas da bronze, iguais para todas as linhas de uma carga."""
    return {
        "_ingested_at": (agora or datetime.now(UTC)).astimezone(UTC).isoformat(),
        "_source": fonte,
        "_ingestion_mode": "batch",
        "_batch_id": batch_id,
        "_op": op,
        "cod_empresa": marca,
    }


def sql_merge(
    tabela: str, staging: str, colunas: Sequence[str], chave: Sequence[str], atualizar: bool
) -> str:
    """MERGE da staging na tabela bronze pela chave (sem valores: só nomes de colunas)."""
    for nome in (*colunas, *chave):
        if not _IDENTIFICADOR.fullmatch(nome):
            raise ValueError(f"nome de coluna inválido: {nome!r}")
    if not chave:
        raise ValueError("informe ao menos uma coluna de chave")
    if faltando := set(chave) - set(colunas):
        raise ValueError(f"colunas da chave fora da tabela: {sorted(faltando)}")

    condicao = " AND ".join(f"T.`{c}` = S.`{c}`" for c in chave)
    lista = ", ".join(f"`{c}`" for c in colunas)
    valores = ", ".join(f"S.`{c}`" for c in colunas)
    sql = f"MERGE `{tabela}` T USING `{staging}` S ON {condicao}\n"
    if atualizar:
        atribuicoes = ", ".join(f"`{c}` = S.`{c}`" for c in colunas if c not in chave)
        sql += f"WHEN MATCHED THEN UPDATE SET {atribuicoes}\n"
    sql += f"WHEN NOT MATCHED THEN INSERT ({lista}) VALUES ({valores})"
    return sql


def mesclar(
    *,
    projeto: str,
    dataset: str,
    tabela: str,
    linhas: Iterable[Mapping[str, Any]],
    chave: Sequence[str],
    rotulos: Mapping[str, str],
    batch_id: str,
    atualizar: bool = False,
) -> int:
    """Grava ``linhas`` (já com as colunas técnicas) na bronze, sem duplicar. Retorna o total."""
    from google.cloud import bigquery  # importação tardia: os testes não precisam do cliente

    cliente = bigquery.Client(project=projeto)
    destino = f"{projeto}.{dataset}.{tabela}"
    staging = f"{projeto}.{dataset}.stg__{tabela}__{re.sub(r'[^A-Za-z0-9_]', '_', batch_id)}"
    registros = list(linhas)
    if not registros:
        log.info("%s: nada a carregar", destino)
        return 0

    schema = cliente.get_table(destino).schema
    try:
        cliente.load_table_from_json(
            registros,
            staging,
            job_config=bigquery.LoadJobConfig(
                schema=schema,
                write_disposition=bigquery.WriteDisposition.WRITE_TRUNCATE,
                source_format=bigquery.SourceFormat.NEWLINE_DELIMITED_JSON,
                labels=dict(rotulos),
            ),
        ).result()
        sql = sql_merge(destino, staging, [c.name for c in schema], chave, atualizar)
        job = cliente.query(sql, job_config=bigquery.QueryJobConfig(labels=dict(rotulos)))
        job.result()
    finally:
        cliente.delete_table(staging, not_found_ok=True)

    log.info(
        "%s: %s linhas recebidas, %s gravadas", destino, len(registros), job.num_dml_affected_rows
    )
    return len(registros)
