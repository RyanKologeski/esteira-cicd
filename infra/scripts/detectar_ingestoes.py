"""Descobre QUAIS ingestões um conjunto de commits alterou (matrix do CI/CD).

Uso:
    python infra/scripts/detectar_ingestoes.py --base <sha> --head <sha> [--plataforma-...]
    python infra/scripts/detectar_ingestoes.py --todas

Imprime uma lista JSON (ex.: ["swapi"]) e, no GitHub Actions, grava `ingestoes=<json>`
no $GITHUB_OUTPUT.

Regras:
  - arquivo em ingestoes/<nome>/...  -> <nome>, se a pasta ainda existir com ingestao.yaml
  - --todas, ou base ausente/zerada  -> todas as ingestões
  - --plataforma-dispara-todas (CI)  -> mudança em workflow, script ou template valida todas
"""

from __future__ import annotations

import argparse
import json
import os
import subprocess
from pathlib import Path

RAIZ = Path(__file__).resolve().parents[2]
PASTA = RAIZ / "ingestoes"
CAMINHOS_PLATAFORMA = (".github/workflows/", "infra/scripts/", "ingestoes/_template/")


def existentes(pasta: Path = PASTA) -> list[str]:
    return sorted(
        p.name
        for p in pasta.iterdir()
        if p.is_dir() and not p.name.startswith("_") and (p / "ingestao.yaml").is_file()
    )


def selecionar(arquivos: list[str], todas: list[str], plataforma_dispara_todas: bool) -> list[str]:
    if plataforma_dispara_todas and any(a.startswith(CAMINHOS_PLATAFORMA) for a in arquivos):
        return list(todas)
    alteradas = {
        partes[1]
        for a in arquivos
        if (partes := a.split("/")) and len(partes) > 2 and partes[0] == "ingestoes"
    }
    return sorted(alteradas & set(todas))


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
    parser = argparse.ArgumentParser()
    parser.add_argument("--base", default="")
    parser.add_argument("--head", default="HEAD")
    parser.add_argument("--todas", action="store_true")
    parser.add_argument("--plataforma-dispara-todas", action="store_true")
    args = parser.parse_args()

    todas = existentes()
    arquivos = None
    if not args.todas and args.base.strip("0"):
        arquivos = arquivos_alterados(args.base, args.head)
    resultado = (
        todas if arquivos is None else selecionar(arquivos, todas, args.plataforma_dispara_todas)
    )

    saida = json.dumps(resultado)
    print(saida)
    if destino := os.environ.get("GITHUB_OUTPUT"):
        with open(destino, "a", encoding="utf-8") as f:
            f.write(f"ingestoes={saida}\n")


if __name__ == "__main__":
    main()
