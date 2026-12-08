"""Esqueleto de uma ingestão. Troque à vontade.

Fluxo mínimo do contrato: extrai -> grava o bruto na landing -> carrega a bronze
sem duplicar -> termina com 0 (sucesso) ou outro código (falha).
"""

from __future__ import annotations

import logging
import sys

import requests as rq

from carga_bigquery import colunas_tecnicas, mesclar
from plataforma import Ambiente, gravar_landing, novo_batch_id

logging.basicConfig(level=logging.INFO, format="%(levelname)s %(name)s %(message)s")
log = logging.getLogger("ingestao")

OBJETO = "personagens"  # = tabela em schemas/personagens.json


def extrair() -> list[dict]:
    """Leia a fonte aqui (API, banco, arquivo). Devolva os registros como a fonte entrega."""
    dados = rq.get("https://swapi.dev/api/people/1").json()
    return [dados]


def main() -> int:
    amb = Ambiente.ler()
    batch_id = novo_batch_id()
    registros = extrair()

    arquivo = gravar_landing(amb, OBJETO, batch_id, registros)
    log.info("landing: %s registros em %s", len(registros), arquivo)

    tecnicas = colunas_tecnicas(batch_id=batch_id, marca=amb.marca, fonte=amb.fonte)
    mesclar(
        projeto=amb.projeto,
        dataset=amb.dataset_bronze,
        tabela=OBJETO,
        linhas=[{**r, **tecnicas} for r in registros],
        chave=["id", "atualizado_em"],  # chave + versão: guarda o histórico sem duplicar
        rotulos=amb.rotulos(),
        batch_id=batch_id,
    )
    return 0


if __name__ == "__main__":
    sys.exit(main())
