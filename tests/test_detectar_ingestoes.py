"""Detecção das ingestões alteradas (infra/scripts/detectar_ingestoes.py)."""

import importlib.util
from pathlib import Path

RAIZ = Path(__file__).resolve().parents[1]
_spec = importlib.util.spec_from_file_location(
    "detectar_ingestoes", RAIZ / "infra" / "scripts" / "detectar_ingestoes.py"
)
detectar = importlib.util.module_from_spec(_spec)
_spec.loader.exec_module(detectar)

TODAS = ["outra/swapi", "lab/swapi", "lab/thelook"]


def test_mudanca_numa_ingestao_seleciona_so_ela():
    arquivos = ["ingestion/batch/lab/swapi/swapi/cliente.py", "README.md"]
    assert detectar.selecionar(arquivos, TODAS, plataforma_dispara_todas=False) == ["lab/swapi"]


def test_mesma_fonte_em_outra_marca_nao_e_selecionada():
    arquivos = ["ingestion/batch/outra/swapi/main.py"]
    assert detectar.selecionar(arquivos, TODAS, plataforma_dispara_todas=False) == ["outra/swapi"]


def test_mudanca_so_no_manifesto_tambem_seleciona():
    arquivos = ["ingestion/batch/lab/thelook/ingestao.yaml"]
    assert detectar.selecionar(arquivos, TODAS, plataforma_dispara_todas=False) == ["lab/thelook"]


def test_docs_infra_e_biblioteca_comum_nao_selecionam_nada():
    arquivos = ["README.md", "infra/terraform/envs/hml/main.tf", "ingestion/common/src/x.py"]
    assert detectar.selecionar(arquivos, TODAS, plataforma_dispara_todas=False) == []


def test_ingestao_removida_template_e_arquivo_solto_nao_entram():
    arquivos = [
        "ingestion/batch/lab/antiga/main.py",
        "ingestion/batch/_template/Dockerfile",
        "ingestion/batch/lab/README.md",
        "ingestion/batch/Dockerfile",
    ]
    assert detectar.selecionar(arquivos, TODAS, plataforma_dispara_todas=False) == []


def test_no_ci_mudanca_de_plataforma_valida_todas():
    arquivos = [".github/workflows/ci.yml"]
    assert detectar.selecionar(arquivos, TODAS, plataforma_dispara_todas=True) == TODAS
    assert detectar.selecionar(arquivos, TODAS, plataforma_dispara_todas=False) == []


def test_existentes_ignora_template_e_pastas_sem_manifesto(tmp_path):
    for caminho in ("_template", "lab/swapi", "lab/rascunho", "lab/_velha", "outra"):
        (tmp_path / caminho).mkdir(parents=True)
    (tmp_path / "_template" / "ingestao.yaml").write_text("fonte: x")
    (tmp_path / "lab" / "swapi" / "ingestao.yaml").write_text("fonte: swapi")
    (tmp_path / "lab" / "_velha" / "ingestao.yaml").write_text("fonte: velha")

    assert detectar.existentes(tmp_path) == ["lab/swapi"]


def test_no_ambiente_filtra_pelo_manifesto(tmp_path):
    manifestos = {
        "lab/pronta": "ambientes: [hml, prd]",
        "lab/em_teste": "ambientes: [hml]",
        "lab/sem_campo": "fonte: sem_campo",
        "lab/invalida": "ambientes: prd",
    }
    for ingestao, texto in manifestos.items():
        (tmp_path / ingestao).mkdir(parents=True)
        (tmp_path / ingestao / "ingestao.yaml").write_text(texto, encoding="utf-8")
    todas = sorted(manifestos)

    assert detectar.no_ambiente(todas, "prd", tmp_path) == ["lab/pronta"]
    assert detectar.no_ambiente(todas, "hml", tmp_path) == ["lab/em_teste", "lab/pronta"]


def test_no_ambiente_mantem_so_as_alteradas(tmp_path):
    for ingestao in ("lab/a", "lab/b"):
        (tmp_path / ingestao).mkdir(parents=True)
        (tmp_path / ingestao / "ingestao.yaml").write_text("ambientes: [hml, prd]")

    assert detectar.no_ambiente(["lab/b"], "prd", tmp_path) == ["lab/b"]
    assert detectar.no_ambiente([], "prd", tmp_path) == []
