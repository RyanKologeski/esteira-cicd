import json
import re
from datetime import UTC, datetime
from pathlib import Path

from extrair_pedidos import CONSULTA, para_linha

PASTA = Path(__file__).resolve().parents[1]


def test_para_linha_converte_datas_e_mantem_o_resto():
    criado = datetime(2026, 11, 30, 13, 5, tzinfo=UTC)

    linha = para_linha(
        {"order_id": 1, "status": "Shipped", "created_at": criado, "returned_at": None}
    )

    assert linha == {
        "order_id": 1,
        "status": "Shipped",
        "created_at": "2026-11-30T13:05:00+00:00",
        "returned_at": None,
    }


def test_consulta_e_filtrada_pela_data_de_referencia():
    assert "@data_referencia" in CONSULTA


def test_colunas_da_consulta_batem_com_o_schema():
    select = re.search(r"SELECT(.*?)FROM", CONSULTA, re.S | re.I).group(1)
    colunas_sql = [c.strip() for c in select.split(",")]
    schema = json.loads((PASTA / "schemas" / "pedidos.json").read_text(encoding="utf-8"))

    assert colunas_sql == [c["name"] for c in schema]
