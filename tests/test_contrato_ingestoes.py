"""Confere o CONTRATO de todas as ingestões de ingestion/batch/<marca>/<fonte>/.

As ingestões são descobertas sozinhas: uma fonte nova entra nestes testes sem
ninguém escrever nada. Se falhar, a mensagem diz o que ajustar na pasta.
O código dentro da pasta é livre: aqui só se confere o que a plataforma lê.
"""

from __future__ import annotations

import json
import re
from pathlib import Path

import pytest
import yaml

RAIZ = Path(__file__).resolve().parents[1]
PASTA = RAIZ / "ingestion" / "batch"
TEMPLATE = PASTA / "_template"
MARCAS = sorted(p for p in PASTA.iterdir() if p.is_dir() and not p.name.startswith(("_", ".")))
INGESTOES = sorted(
    f for m in MARCAS for f in m.iterdir() if f.is_dir() and not f.name.startswith(("_", "."))
)

OBRIGATORIOS = {"fonte", "marca", "descricao", "dominio", "dono", "ambientes", "tabelas"}
OPCIONAIS = {"nome_exibicao", "segredos", "recursos", "variaveis", "rede"}
REDES = {"privada"}
# hml sempre: prd recebe a imagem testada em hml.
AMBIENTES = ({"hml"}, {"hml", "prd"})
RECURSOS = {"cpu", "memoria", "timeout", "tentativas", "tasks", "paralelismo"}
VARIAVEIS_DA_PLATAFORMA = {
    "PROJETO",
    "AMBIENTE",
    "MARCA",
    "FONTE",
    "DOMINIO",
    "DONO",
    "DATASET_BRONZE",
    "BUCKET_LANDING",
    "VERSAO",
}
PREFIXOS_RESERVADOS = ("SECRET_", "CLOUD_RUN_")
COLUNAS_RESERVADAS = {"cod_empresa", "payload"}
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
    "RECORD",
    "STRUCT",
}


def _nome(pasta: Path) -> str:
    """Caminho da ingestão nas mensagens: ingestion/batch/<marca>/<fonte>."""
    return pasta.relative_to(RAIZ).as_posix()


def _id(pasta: Path) -> str:
    """Nome do caso de teste: <marca>/<fonte>."""
    return f"{pasta.parent.name}/{pasta.name}"


def _manifesto(pasta: Path) -> dict:
    dados = yaml.safe_load((pasta / "ingestao.yaml").read_text(encoding="utf-8"))
    assert isinstance(dados, dict), f"{_nome(pasta)}/ingestao.yaml precisa ser um mapeamento YAML"
    return dados


def _erros_do_manifesto(pasta: Path, m: dict) -> list[str]:
    erros = []
    if faltando := OBRIGATORIOS - set(m):
        erros.append(f"faltam os campos {sorted(faltando)}")
    if desconhecidos := set(m) - OBRIGATORIOS - OPCIONAIS:
        erros.append(f"campos desconhecidos: {sorted(desconhecidos)}")
    if not re.fullmatch(r"[a-z][a-z0-9_]{1,30}", str(m.get("fonte", ""))):
        erros.append("fonte: snake_case minúsculo, começando por letra")
    if not re.fullmatch(r"[a-z][a-z0-9]{1,15}", str(m.get("marca", ""))):
        erros.append("marca: código curto em minúsculas (ex.: lab)")
    # Lista aberta: a plataforma vai ganhando domínios (ex.: pesquisas, da nexus).
    if not re.fullmatch(r"[a-z][a-z0-9_]{1,30}", str(m.get("dominio", ""))):
        erros.append("dominio: snake_case minúsculo (ex.: comercial, financeiro, pessoas)")
    if not re.fullmatch(r"[a-z0-9_-]{1,63}", str(m.get("dono", ""))):
        erros.append("dono: use [a-z0-9_-]")
    if not str(m.get("descricao") or "").strip():
        erros.append("descricao: preencha")

    ambientes = m.get("ambientes")
    if (
        not isinstance(ambientes, list)
        or len(ambientes) != len(set(map(str, ambientes)))
        or set(map(str, ambientes)) not in AMBIENTES
    ):
        erros.append("ambientes: [hml] (só hml, em teste) ou [hml, prd] (pronta para prd)")

    tabelas = m.get("tabelas")
    if not isinstance(tabelas, list):
        erros.append("tabelas: lista de {nome, descricao} (pode ser [] durante o mapeamento)")
    else:
        for t in tabelas:
            if not isinstance(t, dict) or not re.fullmatch(r"[a-z][a-z0-9_]*", str(t.get("nome"))):
                erros.append(f"tabela {t!r}: use '- nome: <tabela>' em snake_case")
            elif set(t) - {"nome", "descricao"}:
                erros.append(f"tabela {t['nome']}: só 'nome' e 'descricao'")

    for s in m.get("segredos") or []:
        if not re.fullmatch(r"[a-z][a-z0-9-]{1,40}", str(s)):
            erros.append(f"segredo {s!r}: use [a-z0-9-] (ex.: api-token)")

    recursos = m.get("recursos") or {}
    if set(recursos) - RECURSOS:
        erros.append(f"recursos: só {sorted(RECURSOS)}")
    tasks = recursos.get("tasks", 1)
    if not isinstance(tasks, int) or tasks < 1:
        erros.append("recursos.tasks: inteiro >= 1")
    if not isinstance(recursos.get("paralelismo", 1), int):
        erros.append("recursos.paralelismo: inteiro")

    if "rede" in m and m["rede"] not in REDES:
        erros.append(f"rede: só {sorted(REDES)} (ou omita para sair pela internet)")

    for nome in m.get("variaveis") or {}:
        if nome in VARIAVEIS_DA_PLATAFORMA or nome.startswith(PREFIXOS_RESERVADOS):
            erros.append(f"variável {nome}: nome reservado da plataforma")
        elif not re.fullmatch(r"[A-Z][A-Z0-9_]*", nome):
            erros.append(f"variável {nome}: use MAIUSCULAS_COM_UNDERLINE")
    return erros


def _erros_dos_schemas(pasta: Path, m: dict) -> list[str]:
    erros = []
    for t in m.get("tabelas") or []:
        arquivo = pasta / "schemas" / f"{t['nome']}.json"
        if not arquivo.is_file():
            erros.append(f"crie schemas/{t['nome']}.json")
            continue
        colunas = json.loads(arquivo.read_text(encoding="utf-8"))
        if not colunas:
            erros.append(f"{arquivo.name} está vazio")
        for c in colunas:
            nome = c.get("name", "")
            if nome.startswith("_") or nome in COLUNAS_RESERVADAS:
                erros.append(f"{arquivo.name}: '{nome}' é reservado às colunas técnicas")
            if not re.fullmatch(r"[a-z][a-z0-9_]*", nome):
                erros.append(f"{arquivo.name}: coluna '{nome}' em snake_case, sem acento")
            if str(c.get("type", "")).upper() not in TIPOS_BQ:
                erros.append(f"{arquivo.name}: tipo {c.get('type')!r} da coluna '{nome}'")
    return erros


def test_existe_ao_menos_uma_ingestao():
    # A plataforma nasce sem ingestões: a primeira entra pelo próprio PR dela.
    if not INGESTOES:
        pytest.skip(f"nenhuma ingestão ainda em {_nome(PASTA)}/<marca>/<fonte>/")


@pytest.mark.parametrize("marca", MARCAS, ids=lambda p: p.name)
def test_primeiro_nivel_e_a_marca(marca):
    """ingestion/batch/<marca>/ só agrupa as ingestões; o manifesto fica um nível abaixo."""
    assert re.fullmatch(r"[a-z][a-z0-9]{1,15}", marca.name), (
        f"{_nome(marca)}/: o primeiro nível é a marca (código curto em minúsculas, ex.: lab)."
        " A ingestão fica em ingestion/batch/<marca>/<fonte>/"
    )
    assert not (marca / "ingestao.yaml").exists(), (
        f"{_nome(marca)}/ingestao.yaml: mova a ingestão para ingestion/batch/<marca>/{marca.name}/"
    )


@pytest.mark.parametrize("pasta", INGESTOES, ids=_id)
def test_pasta_tem_os_arquivos_do_contrato(pasta):
    for arquivo in ("ingestao.yaml", "Dockerfile", "requirements.txt"):
        assert (pasta / arquivo).is_file(), f"crie {_nome(pasta)}/{arquivo} (veja o _template)"


@pytest.mark.parametrize("pasta", INGESTOES, ids=_id)
def test_manifesto_valido(pasta):
    m = _manifesto(pasta)
    erros = _erros_do_manifesto(pasta, m)
    if m.get("fonte") != pasta.name:
        erros.append(f"'fonte: {m.get('fonte')}' deve ser igual ao nome da pasta ({pasta.name})")
    if m.get("marca") != pasta.parent.name:
        erros.append(
            f"'marca: {m.get('marca')}' deve ser igual à pasta da marca ({pasta.parent.name})"
        )
    assert not erros, f"{_nome(pasta)}/ingestao.yaml:\n  " + "\n  ".join(erros)


@pytest.mark.parametrize("pasta", INGESTOES, ids=_id)
def test_cada_tabela_tem_schema_valido(pasta):
    erros = _erros_dos_schemas(pasta, _manifesto(pasta))
    assert not erros, f"{_nome(pasta)}:\n  " + "\n  ".join(erros)


@pytest.mark.parametrize("pasta", INGESTOES, ids=_id)
def test_dockerfile_embute_a_versao(pasta):
    texto = (pasta / "Dockerfile").read_text(encoding="utf-8")
    dica = (
        f"{_nome(pasta)}/Dockerfile: mantenha 'ARG VERSAO' e 'ENV VERSAO=${{VERSAO}}' do template"
    )
    assert re.search(r"^ARG VERSAO", texto, re.M), dica
    assert "VERSAO=${VERSAO}" in texto, dica


@pytest.mark.parametrize("pasta", INGESTOES, ids=_id)
def test_tem_documentacao_e_contrato_de_dados(pasta):
    m = _manifesto(pasta)
    marca, dominio = str(m.get("marca")), str(m.get("dominio"))
    assert (RAIZ / "docs" / "fontes" / marca / f"{pasta.name}.md").is_file(), (
        f"crie docs/fontes/{marca}/{pasta.name}.md (mapeamento da fonte)"
    )
    assert (RAIZ / "governance" / "contratos" / marca / dominio / pasta.name).is_dir(), (
        f"crie governance/contratos/{marca}/{dominio}/{pasta.name}/"
    )


def test_template_segue_o_proprio_contrato():
    m = _manifesto(TEMPLATE)
    erros = _erros_do_manifesto(TEMPLATE, m) + _erros_dos_schemas(TEMPLATE, m)
    assert not erros, "_template:\n  " + "\n  ".join(erros)
