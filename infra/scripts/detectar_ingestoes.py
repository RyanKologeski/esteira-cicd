"""Descobre QUAIS ingestões um conjunto de commits alterou (matriz do CI e do CD).

Uso:
    python infra/scripts/detectar_ingestoes.py --base <sha> --head <sha>
        [--plataforma-dispara-todas] [--ambiente <hml|prd>]
    python infra/scripts/detectar_ingestoes.py --todas [--ambiente <hml|prd>]

Cada ingestão fica em ingestion/batch/<marca>/<fonte>/ e é identificada por
"<marca>/<fonte>". Imprime uma lista JSON (ex.: ["lab/swapi"]) e, no
GitHub Actions, grava `ingestoes=<json>` no $GITHUB_OUTPUT (outro nome com --saida).

Regras:
  - arquivo em ingestion/batch/<marca>/<fonte>/... -> "<marca>/<fonte>", se a pasta
    ainda existir com ingestao.yaml
  - --todas, ou base ausente/zerada/fora do histórico -> todas as ingestões
  - --plataforma-dispara-todas (CI) -> mudança em workflow, script ou template valida todas
  - --ambiente <amb> (CD) -> só as que têm <amb> em "ambientes:" no ingestao.yaml
   , as mesmas que o envs/<amb> do Terraform cria

Cada imagem depende só da própria pasta: mudança em ingestion/common não seleciona
nada (quem usa a biblioteca tem uma cópia dela na pasta).
"""

from __future__ import annotations

import argparse
import json
import os
import subprocess
from pathlib import Path

RAIZ = Path(__file__).resolve().parents[2]
PASTA = RAIZ / "ingestion" / "batch"
PREFIXO = "ingestion/batch/"
CAMINHOS_PLATAFORMA = (".github/workflows/", "infra/scripts/", "ingestion/batch/_template/")


def existentes(pasta: Path = PASTA) -> list[str]:
    """Ingestões no repositório ("<marca>/<fonte>"): pastas com ingestao.yaml.

    Pastas que começam com '_' (como o _template) ficam de fora, no nível da marca
    e no da fonte.
    """
    return sorted(
        f"{marca.name}/{fonte.name}"
        for marca in pasta.iterdir()
        if marca.is_dir() and not marca.name.startswith("_")
        for fonte in marca.iterdir()
        if fonte.is_dir() and not fonte.name.startswith("_") and (fonte / "ingestao.yaml").is_file()
    )


def selecionar(arquivos: list[str], todas: list[str], plataforma_dispara_todas: bool) -> list[str]:
    """Ingestões tocadas pelos arquivos alterados."""
    if plataforma_dispara_todas and any(a.startswith(CAMINHOS_PLATAFORMA) for a in arquivos):
        return list(todas)
    alteradas = {
        "/".join(a.removeprefix(PREFIXO).split("/")[:2])
        for a in arquivos
        if a.startswith(PREFIXO) and a.count("/") >= 4
    }
    return sorted(alteradas & set(todas))


def no_ambiente(ingestoes: list[str], ambiente: str, pasta: Path = PASTA) -> list[str]:
    """Só as ingestões com `ambiente` em "ambientes:" no manifesto."""
    import yaml  # só o CD usa este filtro; a detecção do CI não precisa do PyYAML

    def ambientes(ingestao: str) -> list:
        manifesto = yaml.safe_load((pasta / ingestao / "ingestao.yaml").read_text(encoding="utf-8"))
        valor = manifesto.get("ambientes") if isinstance(manifesto, dict) else None
        return valor if isinstance(valor, list) else []

    return [i for i in ingestoes if ambiente in ambientes(i)]


def arquivos_alterados(base: str, head: str) -> list[str] | None:
    """Arquivos entre base e head; None se a base não existir no histórico."""
    try:
        saida = subprocess.run(
            ["git", "diff", "--name-only", f"{base}...{head}"],
            cwd=RAIZ,
            check=True,
            capture_output=True,
            text=True,
        ).stdout
    except subprocess.CalledProcessError:
        return None
    return [linha for linha in saida.splitlines() if linha]


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("--base", default="")
    parser.add_argument("--head", default="HEAD")
    parser.add_argument("--todas", action="store_true")
    parser.add_argument("--plataforma-dispara-todas", action="store_true")
    parser.add_argument("--ambiente", choices=["hml", "prd"])
    parser.add_argument("--saida", default="ingestoes", help="nome da saída no $GITHUB_OUTPUT")
    args = parser.parse_args()

    todas = existentes()
    arquivos = None
    if not args.todas and args.base.strip("0"):
        arquivos = arquivos_alterados(args.base, args.head)
    resultado = (
        todas if arquivos is None else selecionar(arquivos, todas, args.plataforma_dispara_todas)
    )
    if args.ambiente:
        resultado = no_ambiente(resultado, args.ambiente)

    saida = json.dumps(resultado)
    print(saida)
    if destino := os.environ.get("GITHUB_OUTPUT"):
        with open(destino, "a", encoding="utf-8") as f:
            f.write(f"{args.saida}={saida}\n")


if __name__ == "__main__":
    main()
