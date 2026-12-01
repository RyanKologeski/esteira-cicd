from datetime import UTC, datetime

from app.main import caminho_objeto, montar_registro


def test_montar_registro_tem_campos_esperados():
    agora = datetime(2026, 12, 1, 22, 30, tzinfo=UTC)
    registro = montar_registro("hml", "abc123", agora)

    assert registro["ambiente"] == "hml"
    assert registro["versao"] == "abc123"
    assert registro["executado_em"] == "2026-12-01T22:30:00+00:00"
    assert len(registro["execucao_id"]) == 36


def test_caminho_objeto_particiona_por_data():
    registro = montar_registro("hml", "abc123", datetime(2026, 12, 1, tzinfo=UTC))

    assert caminho_objeto(registro) == (f"execucoes/dt=2026-12-01/{registro['execucao_id']}.json")
