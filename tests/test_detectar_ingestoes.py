import importlib.util
from pathlib import Path

RAIZ = Path(__file__).resolve().parents[1]
_spec = importlib.util.spec_from_file_location(
    "detectar_ingestoes", RAIZ / "infra" / "scripts" / "detectar_ingestoes.py"
)
detectar = importlib.util.module_from_spec(_spec)
_spec.loader.exec_module(detectar)

TODAS = ["swapi", "thelook"]


def test_mudanca_numa_ingestao_seleciona_so_ela():
    arquivos = ["ingestoes/swapi/cliente.py", "README.md"]
    assert detectar.selecionar(arquivos, TODAS, plataforma_dispara_todas=False) == ["swapi"]


def test_mudanca_so_em_docs_ou_infra_nao_seleciona_nada():
    arquivos = ["README.md", "infra/terraform/ingestoes.tf"]
    assert detectar.selecionar(arquivos, TODAS, plataforma_dispara_todas=False) == []


def test_ingestao_removida_ou_template_nao_entram():
    arquivos = ["ingestoes/antiga/main.py", "ingestoes/_template/Dockerfile"]
    assert detectar.selecionar(arquivos, TODAS, plataforma_dispara_todas=False) == []


def test_no_ci_mudanca_de_plataforma_valida_todas():
    arquivos = [".github/workflows/ci.yml"]
    assert detectar.selecionar(arquivos, TODAS, plataforma_dispara_todas=True) == TODAS
    assert detectar.selecionar(arquivos, TODAS, plataforma_dispara_todas=False) == []


def test_existentes_ignora_template_e_pastas_sem_manifesto(tmp_path):
    for nome in ("_template", "swapi", "rascunho"):
        (tmp_path / nome).mkdir()
    (tmp_path / "_template" / "ingestao.yaml").write_text("nome: x")
    (tmp_path / "swapi" / "ingestao.yaml").write_text("nome: swapi")

    assert detectar.existentes(tmp_path) == ["swapi"]
