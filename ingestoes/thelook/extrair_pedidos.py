"""Ingestão TheLook: pedidos de um dia -> bronze_thelook.pedidos.

Incremental por dia: DATA_REFERENCIA (padrão: ontem, D-1) define quais pedidos extrair,
e a carga substitui só a partição daquele dia. Reprocessar um dia = rodar de novo com a data.
"""

from __future__ import annotations

import logging
import os
from collections import Counter
from datetime import date, datetime
from pathlib import Path

from carga_bigquery import carregar_particao, data_referencia

logging.basicConfig(level=logging.INFO, format="%(levelname)s %(name)s %(message)s")
log = logging.getLogger("thelook")

CONSULTA = (Path(__file__).parent / "consulta.sql").read_text(encoding="utf-8")


def para_linha(registro: dict) -> dict:
    """Linha do banco -> JSON da carga: datas em ISO 8601, o resto como veio."""
    return {
        chave: valor.isoformat() if isinstance(valor, datetime | date) else valor
        for chave, valor in registro.items()
    }


def extrair(projeto: str, data_ref: date) -> list[dict]:
    from google.cloud import bigquery

    cliente = bigquery.Client(project=projeto)
    config = bigquery.QueryJobConfig(
        query_parameters=[bigquery.ScalarQueryParameter("data_referencia", "DATE", data_ref)]
    )
    return [para_linha(dict(linha)) for linha in cliente.query(CONSULTA, job_config=config)]


if __name__ == "__main__":
    projeto = os.environ["PROJECT_ID"]
    data_ref = data_referencia(dias_atras_padrao=1)
    pedidos = extrair(projeto, data_ref)
    log.info("data_referencia=%s: %s pedidos extraídos", data_ref, len(pedidos))
    log.info("pedidos por status: %s", dict(Counter(p["status"] for p in pedidos)))
    carregar_particao(projeto, os.environ["DATASET"], "pedidos", pedidos, data_ref)
