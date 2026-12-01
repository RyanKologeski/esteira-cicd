"""Job de exemplo da esteira: registra a execução no GCS e no BigQuery.

Configurado só por variáveis de ambiente (injetadas no deploy do Cloud Run Job):
    PROJECT_ID, AMBIENTE, BUCKET, DATASET, TABELA, VERSAO
"""

from __future__ import annotations

import json
import logging
import os
import time
import uuid
from datetime import UTC, datetime

logging.basicConfig(level=logging.INFO, format="%(levelname)s %(message)s")
log = logging.getLogger("esteira")


def montar_registro(ambiente: str, versao: str, agora: datetime | None = None) -> dict:
    """Monta a linha que vai para o BigQuery (e o JSON que vai para o GCS)."""
    agora = agora or datetime.now(UTC)
    return {
        "execucao_id": str(uuid.uuid4()),
        "ambiente": ambiente,
        "versao": versao,
        "executado_em": agora.isoformat(),
    }


def caminho_objeto(registro: dict) -> str:
    """Caminho do objeto no bucket, particionado por data."""
    data = registro["executado_em"][:10]
    return f"execucoes/dt={data}/{registro['execucao_id']}.json"


def gravar_gcs(projeto: str, bucket: str, registro: dict) -> str:
    from google.cloud import storage

    destino = caminho_objeto(registro)
    blob = storage.Client(project=projeto).bucket(bucket).blob(destino)
    blob.upload_from_string(json.dumps(registro), content_type="application/json")
    return f"gs://{bucket}/{destino}"


def gravar_bigquery(projeto: str, dataset: str, tabela: str, registro: dict) -> str:
    from google.cloud import bigquery

    cliente = bigquery.Client(project=projeto)
    tabela_id = f"{projeto}.{dataset}.{tabela}"
    # Retry curto: a tabela pode ter acabado de ser criada pelo Terraform.
    for tentativa in range(1, 6):
        erros = cliente.insert_rows_json(tabela_id, [registro])
        if not erros:
            return tabela_id
        log.warning("insert falhou (tentativa %s): %s", tentativa, erros)
        time.sleep(5 * tentativa)
    raise RuntimeError(f"Falha ao inserir em {tabela_id}")


def main() -> None:
    projeto = os.environ["PROJECT_ID"]
    ambiente = os.environ["AMBIENTE"]
    registro = montar_registro(ambiente, os.environ.get("VERSAO", "local"))
    log.info("Execução %s", registro)

    uri = gravar_gcs(projeto, os.environ["BUCKET"], registro)
    log.info("Gravado em %s", uri)

    tabela = gravar_bigquery(
        projeto, os.environ["DATASET"], os.environ.get("TABELA", "execucoes"), registro
    )
    log.info("Linha inserida em %s", tabela)


if __name__ == "__main__":
    main()
