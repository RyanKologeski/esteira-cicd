import pytest

from ingestoes.swapi.cliente import buscar_todos


class RespostaFake:
    def __init__(self, corpo: dict):
        self._corpo = corpo

    def raise_for_status(self) -> None:
        pass

    def json(self) -> dict:
        return self._corpo


class SessaoFake:
    """Simula a SWAPI: um dicionário url -> corpo da página."""

    def __init__(self, paginas: dict[str, dict]):
        self.paginas = paginas
        self.urls_chamadas: list[str] = []

    def get(self, url: str, timeout: int) -> RespostaFake:
        self.urls_chamadas.append(url)
        return RespostaFake(self.paginas[url])


BASE = "https://api.teste"


def test_segue_paginacao_ate_o_fim():
    sessao = SessaoFake(
        {
            f"{BASE}/people/": {
                "count": 3,
                "next": f"{BASE}/people/?page=2",
                "results": [{"name": "Luke"}, {"name": "Leia"}],
            },
            f"{BASE}/people/?page=2": {"count": 3, "next": None, "results": [{"name": "Han"}]},
        }
    )

    registros = buscar_todos(sessao, "people", BASE)

    assert [r["name"] for r in registros] == ["Luke", "Leia", "Han"]
    assert sessao.urls_chamadas == [f"{BASE}/people/", f"{BASE}/people/?page=2"]


def test_falha_se_total_diverge_do_count():
    sessao = SessaoFake(
        {f"{BASE}/planets/": {"count": 60, "next": None, "results": [{"name": "Tatooine"}]}}
    )

    with pytest.raises(RuntimeError, match="lidos 1, API informa 60"):
        buscar_todos(sessao, "planets", BASE)


def test_falha_se_api_vazia():
    sessao = SessaoFake({f"{BASE}/planets/": {"count": 0, "next": None, "results": []}})

    with pytest.raises(RuntimeError, match="não retornou registros"):
        buscar_todos(sessao, "planets", BASE)
