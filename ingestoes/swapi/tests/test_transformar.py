import json
from pathlib import Path

from transformar import COLUNAS_PESSOAS, ENDPOINTS, para_linha

PASTA = Path(__file__).resolve().parents[1]

LUKE = {
    "name": "Luke Skywalker",
    "height": "172",
    "mass": "77",
    "homeworld": "https://swapi.dev/api/planets/1/",
    "films": ["https://swapi.dev/api/films/1/"],
    "url": "https://swapi.dev/api/people/1/",
}


def test_linha_tem_colunas_e_payload():
    linha = para_linha(LUKE, COLUNAS_PESSOAS)

    assert set(linha) == set(COLUNAS_PESSOAS) | {"payload_json"}
    assert linha["name"] == "Luke Skywalker"
    # campos fora das colunas (films) não se perdem: ficam no payload
    assert json.loads(linha["payload_json"])["films"] == LUKE["films"]


def test_bronze_mantem_valores_como_texto_e_ausentes_como_null():
    linha = para_linha({"name": "Yoda", "mass": 17, "height": "unknown"}, COLUNAS_PESSOAS)

    assert linha["mass"] == "17"
    assert linha["height"] == "unknown"
    assert linha["gender"] is None


def test_colunas_batem_com_os_schemas():
    """O código e schemas/<tabela>.json precisam ter as mesmas colunas."""
    for tabela, (_, colunas) in ENDPOINTS.items():
        schema = json.loads((PASTA / "schemas" / f"{tabela}.json").read_text(encoding="utf-8"))
        assert [c["name"] for c in schema] == [*colunas, "payload_json"], tabela
