"""Testes de exemplo (rode a partir da pasta da ingestão: python -m pytest tests).

Use só registros inventados, nunca dados reais.
"""

from datetime import UTC, datetime

import pytest

from carga_bigquery import colunas_tecnicas, sql_merge


def test_colunas_tecnicas_da_secao_7_2():
    agora = datetime(2026, 12, 2, 12, 0, tzinfo=UTC)
    colunas = colunas_tecnicas(batch_id="b1", marca="lab", fonte="exemplo", agora=agora)
    assert colunas == {
        "_ingested_at": "2026-12-02T12:00:00+00:00",
        "_source": "exemplo",
        "_ingestion_mode": "batch",
        "_batch_id": "b1",
        "_op": None,
        "cod_empresa": "lab",
    }


def test_merge_por_chave_e_versao_so_insere_o_que_falta():
    sql = sql_merge(
        "p.d.t", "p.d.s", ["id", "atualizado_em", "nome"], ["id", "atualizado_em"], False
    )
    assert "ON T.`id` = S.`id` AND T.`atualizado_em` = S.`atualizado_em`" in sql
    assert "WHEN MATCHED" not in sql
    assert "WHEN NOT MATCHED THEN INSERT" in sql


def test_merge_com_atualizar_sobrescreve_pela_chave():
    sql = sql_merge("p.d.t", "p.d.s", ["id", "nome"], ["id"], True)
    assert "WHEN MATCHED THEN UPDATE SET `nome` = S.`nome`" in sql


def test_chave_precisa_existir_na_tabela():
    with pytest.raises(ValueError, match="fora da tabela"):
        sql_merge("p.d.t", "p.d.s", ["id"], ["codigo"], False)
