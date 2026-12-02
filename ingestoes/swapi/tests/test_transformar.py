import json

from ingestoes.swapi.transformar import COLUNAS_PESSOAS, ENDPOINTS, Metadados, para_linha

META = Metadados(execucao_id="exec-1", versao="abc123", ingerido_em="2026-12-02T01:00:00+00:00")

LUKE = {
    "name": "Luke Skywalker",
    "height": "172",
    "mass": "77",
    "hair_color": "blond",
    "skin_color": "fair",
    "eye_color": "blue",
    "birth_year": "19BBY",
    "gender": "male",
    "homeworld": "https://swapi.dev/api/planets/1/",
    "films": ["https://swapi.dev/api/films/1/"],
    "url": "https://swapi.dev/api/people/1/",
    "created": "2014-12-09T13:50:51.644000Z",
    "edited": "2014-12-20T21:17:56.891000Z",
}


def test_linha_tem_colunas_metadados_e_payload():
    linha = para_linha(LUKE, COLUNAS_PESSOAS, META)

    assert set(linha) == set(COLUNAS_PESSOAS) | {
        "payload_json",
        "_execucao_id",
        "_versao",
        "_ingerido_em",
    }
    assert linha["name"] == "Luke Skywalker"
    assert linha["_versao"] == "abc123"
    # campos fora das colunas (films) não se perdem: ficam no payload
    assert json.loads(linha["payload_json"])["films"] == LUKE["films"]


def test_bronze_mantem_valores_como_texto_e_ausentes_como_null():
    registro = {"name": "Yoda", "mass": 17, "height": "unknown"}

    linha = para_linha(registro, COLUNAS_PESSOAS, META)

    assert linha["mass"] == "17"
    assert linha["height"] == "unknown"
    assert linha["gender"] is None


def test_colunas_batem_com_schema_do_terraform():
    """Python e Terraform declaram as colunas; se divergirem, o insert quebra em produção."""
    import re
    from pathlib import Path

    raiz = Path(__file__).parents[3]
    tf = (raiz / "infra" / "terraform" / "swapi.tf").read_text(encoding="utf-8")
    for tabela, (_, colunas) in ENDPOINTS.items():
        bloco = re.search(rf"{tabela}\s*=\s*\{{.*?colunas\s*=\s*\[(.*?)\]", tf, re.S)
        assert bloco, f"tabela {tabela} não encontrada no swapi.tf"
        colunas_tf = tuple(re.findall(r'"([^"]+)"', bloco.group(1)))
        assert colunas_tf == colunas, f"{tabela}: Python {colunas} != Terraform {colunas_tf}"


def test_endpoints_cobrem_pessoas_e_planetas():
    assert ENDPOINTS["pessoas"][0] == "people"
    assert ENDPOINTS["planetas"][0] == "planets"
