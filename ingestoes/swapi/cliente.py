"""Cliente HTTP da SWAPI: segue a paginação (`next`) com retry em falhas transitórias."""

from __future__ import annotations

import logging

import requests
from requests.adapters import HTTPAdapter
from urllib3.util.retry import Retry

log = logging.getLogger(__name__)

URL_BASE_PADRAO = "https://swapi.dev/api"
TIMEOUT_S = 30
MAX_PAGINAS = 100  # trava de segurança contra loop infinito de paginação


def criar_sessao() -> requests.Session:
    retry = Retry(
        total=5,
        backoff_factor=1,
        status_forcelist=(429, 500, 502, 503, 504),
        allowed_methods=("GET",),
    )
    sessao = requests.Session()
    sessao.mount("https://", HTTPAdapter(max_retries=retry))
    sessao.headers["User-Agent"] = "esteira-cicd-swapi/1.0"
    return sessao


def buscar_todos(
    sessao: requests.Session, endpoint: str, url_base: str = URL_BASE_PADRAO
) -> list[dict]:
    """Percorre todas as páginas de um endpoint.

    Confere o total lido com o `count` da API: se divergir, falha em vez de gravar dado parcial.
    """
    url: str | None = f"{url_base.rstrip('/')}/{endpoint}/"
    registros: list[dict] = []
    esperado: int | None = None
    paginas = 0
    while url:
        paginas += 1
        if paginas > MAX_PAGINAS:
            raise RuntimeError(f"{endpoint}: mais de {MAX_PAGINAS} páginas, abortando")
        resposta = sessao.get(url, timeout=TIMEOUT_S)
        resposta.raise_for_status()
        corpo = resposta.json()
        if esperado is None:
            esperado = corpo.get("count")
        registros.extend(corpo["results"])
        url = corpo.get("next")

    if not registros:
        raise RuntimeError(f"{endpoint}: API não retornou registros")
    if esperado is not None and len(registros) != esperado:
        raise RuntimeError(f"{endpoint}: lidos {len(registros)}, API informa {esperado}")
    log.info("%s: %s registros em %s páginas", endpoint, len(registros), paginas)
    return registros
