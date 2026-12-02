"""Transforma registros da SWAPI em linhas da bronze.

Bronze = fiel à fonte: valores como a API devolve (strings, inclusive "unknown"/"n/a"),
mais o payload completo. As colunas da plataforma (_...) são acrescentadas pelo carga_bigquery.
"""

from __future__ import annotations

import json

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


def para_linha(registro: dict, colunas: tuple[str, ...]) -> dict:
    linha = {coluna: _texto(registro.get(coluna)) for coluna in colunas}
    linha["payload_json"] = json.dumps(registro, ensure_ascii=False, sort_keys=True)
    return linha


def para_linhas(registros: list[dict], colunas: tuple[str, ...]) -> list[dict]:
    return [para_linha(r, colunas) for r in registros]


def _texto(valor: object) -> str | None:
    if valor is None:
        return None
    return valor if isinstance(valor, str) else str(valor)
