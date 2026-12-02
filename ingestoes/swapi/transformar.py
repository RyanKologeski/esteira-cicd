"""Transforma registros da SWAPI em linhas da camada bronze.

Bronze = fiel à fonte: valores ficam como a API devolve (strings, inclusive "unknown"/"n/a"),
mais o payload completo e colunas de metadados de ingestão. Tipagem e limpeza ficam para a silver.
"""

from __future__ import annotations

import json
from dataclasses import dataclass

COLUNAS_PESSOAS = (
    "name",
    "height",
    "mass",
    "hair_color",
    "skin_color",
    "eye_color",
    "birth_year",
    "gender",
    "homeworld",
    "url",
    "created",
    "edited",
)

COLUNAS_PLANETAS = (
    "name",
    "rotation_period",
    "orbital_period",
    "diameter",
    "climate",
    "gravity",
    "terrain",
    "surface_water",
    "population",
    "url",
    "created",
    "edited",
)

# tabela no BigQuery -> (endpoint da API, colunas extraídas)
ENDPOINTS: dict[str, tuple[str, tuple[str, ...]]] = {
    "pessoas": ("people", COLUNAS_PESSOAS),
    "planetas": ("planets", COLUNAS_PLANETAS),
}


@dataclass(frozen=True)
class Metadados:
    execucao_id: str
    versao: str
    ingerido_em: str  # ISO 8601 UTC


def para_linha(registro: dict, colunas: tuple[str, ...], meta: Metadados) -> dict:
    linha = {coluna: _texto(registro.get(coluna)) for coluna in colunas}
    linha["payload_json"] = json.dumps(registro, ensure_ascii=False, sort_keys=True)
    linha["_execucao_id"] = meta.execucao_id
    linha["_versao"] = meta.versao
    linha["_ingerido_em"] = meta.ingerido_em
    return linha


def para_linhas(registros: list[dict], colunas: tuple[str, ...], meta: Metadados) -> list[dict]:
    return [para_linha(r, colunas, meta) for r in registros]


def _texto(valor: object) -> str | None:
    if valor is None:
        return None
    return valor if isinstance(valor, str) else str(valor)
