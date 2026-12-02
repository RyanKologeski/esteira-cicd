"""Valida o CONTRATO de todas as ingestões (descobertas automaticamente).

Uma ingestão nova entra nestes testes sem ninguém escrever nada. Se falhar,
a mensagem diz o que ajustar em ingestoes/<nome>/.
"""

import json
import re
from pathlib import Path

import pytest
import yaml

PASTA = Path(__file__).resolve().parents[1] / "ingestoes"
INGESTOES = sorted(
    p
    for p in PASTA.iterdir()
    if p.is_dir() and not p.name.startswith("_") and p.name != "__pycache__"
)

CAMPOS_OBRIGATORIOS = {"nome", "descricao", "dominio", "dono", "tabelas"}
CAMPOS_PERMITIDOS = CAMPOS_OBRIGATORIOS | {"recursos", "variaveis"}
RECURSOS_PERMITIDOS = {"cpu", "memoria", "timeout", "tentativas"}
VARIAVEIS_DA_PLATAFORMA = {"PROJECT_ID", "AMBIENTE", "DATASET", "VERSAO", "DATA_REFERENCIA"}
TIPOS_BQ = {
    "STRING",
    "INTEGER",
    "INT64",
    "FLOAT",
    "FLOAT64",
    "NUMERIC",
    "BIGNUMERIC",
    "BOOLEAN",
    "BOOL",
    "TIMESTAMP",
    "DATE",
    "DATETIME",
    "TIME",
    "JSON",
    "BYTES",
    "GEOGRAPHY",
}


def _manifesto(pasta: Path) -> dict:
    return yaml.safe_load((pasta / "ingestao.yaml").read_text(encoding="utf-8"))


def test_existe_ao_menos_uma_ingestao():
    assert INGESTOES


@pytest.mark.parametrize("pasta", INGESTOES, ids=lambda p: p.name)
def test_pasta_tem_os_arquivos_do_contrato(pasta):
    for arquivo in ("ingestao.yaml", "Dockerfile", "requirements.txt"):
        assert (pasta / arquivo).is_file(), (
            f"crie ingestoes/{pasta.name}/{arquivo} (veja o _template)"
        )


@pytest.mark.parametrize("pasta", INGESTOES, ids=lambda p: p.name)
def test_manifesto_valido(pasta):
    m = _manifesto(pasta)
    faltando = CAMPOS_OBRIGATORIOS - set(m)
    assert not faltando, f"{pasta.name}/ingestao.yaml: faltam {sorted(faltando)}"
    assert not set(m) - CAMPOS_PERMITIDOS, (
        f"campos desconhecidos: {sorted(set(m) - CAMPOS_PERMITIDOS)}"
    )
    assert m["nome"] == pasta.name, f"'nome: {m['nome']}' deve ser igual à pasta ({pasta.name})"
    assert re.fullmatch(r"[a-z][a-z0-9]{1,19}", m["nome"]), "nome: [a-z0-9], até 20 caracteres"
    for campo in ("dominio", "dono"):
        assert re.fullmatch(r"[a-z0-9_-]{1,63}", m[campo]), f"{campo}: use [a-z0-9_-]"
    assert m["tabelas"], "liste ao menos uma tabela"
    assert not set(m.get("recursos") or {}) - RECURSOS_PERMITIDOS, (
        "recursos: cpu, memoria, timeout, tentativas"
    )
    reservadas = set(m.get("variaveis") or {}) & VARIAVEIS_DA_PLATAFORMA
    assert not reservadas, f"variáveis reservadas da plataforma: {sorted(reservadas)}"


@pytest.mark.parametrize("pasta", INGESTOES, ids=lambda p: p.name)
def test_cada_tabela_tem_schema_valido(pasta):
    for tabela in _manifesto(pasta)["tabelas"]:
        assert re.fullmatch(r"[a-z][a-z0-9_]*", tabela), f"tabela '{tabela}': use [a-z0-9_]"
        arquivo = pasta / "schemas" / f"{tabela}.json"
        assert arquivo.is_file(), f"crie ingestoes/{pasta.name}/schemas/{tabela}.json"
        colunas = json.loads(arquivo.read_text(encoding="utf-8"))
        assert colunas, f"{arquivo.name} está vazio"
        for coluna in colunas:
            assert not coluna["name"].startswith("_"), (
                f"{coluna['name']}: '_' é reservado à plataforma"
            )
            assert coluna["type"].upper() in TIPOS_BQ, f"{coluna['name']}: tipo {coluna['type']}"
