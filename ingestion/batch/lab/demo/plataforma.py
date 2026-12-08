"""O que a plataforma entrega à ingestão (exemplo do template).

Variáveis de ambiente que o Terraform injeta no Cloud Run Job, identificador
da carga, rótulos de custo, leitura dos secrets e gravação na landing (obrigatória:
o dado bruto fica na landing antes de ir para a bronze).
"""

from __future__ import annotations

import json
import os
import uuid
from collections.abc import Iterable, Mapping
from dataclasses import dataclass
from datetime import UTC, date, datetime
from typing import Any


@dataclass(frozen=True)
class Ambiente:
    """Variáveis de ambiente do Job (iguais em hml e prd; só os valores mudam)."""

    projeto: str
    ambiente: str
    marca: str
    fonte: str
    dominio: str
    dono: str
    dataset_bronze: str
    bucket_landing: str
    versao: str

    @classmethod
    def ler(cls, env: Mapping[str, str] | None = None) -> Ambiente:
        env = os.environ if env is None else env
        return cls(
            projeto=env["PROJETO"],
            ambiente=env["AMBIENTE"],
            marca=env["MARCA"],
            fonte=env["FONTE"],
            dominio=env["DOMINIO"],
            dono=env["DONO"],
            dataset_bronze=env["DATASET_BRONZE"],
            bucket_landing=env["BUCKET_LANDING"],
            versao=env.get("VERSAO", "local"),
        )

    def rotulos(self) -> dict[str, str]:
        """Rótulos obrigatórios dos jobs do BigQuery (custo por marca, domínio e fonte)."""
        return {
            "ambiente": self.ambiente,
            "marca": self.marca,
            "dominio": self.dominio,
            "pipeline": f"ingestao_{self.fonte}",
            "dono": self.dono,
        }


def novo_batch_id(agora: datetime | None = None) -> str:
    """Identificador da carga, ordenável pelo horário (UTC). Ex.: 20261202T143000Z-1a2b3c4d."""
    agora = (agora or datetime.now(UTC)).astimezone(UTC)
    return f"{agora:%Y%m%dT%H%M%SZ}-{uuid.uuid4().hex[:8]}"


def segredo(sufixo: str, env: Mapping[str, str] | None = None) -> str:
    """Valor do secret ``<marca>-<fonte>-<sufixo>`` (o Job recebe o nome em SECRET_<SUFIXO>).

    Em desenvolvimento, defina a variável ``SECRET_<SUFIXO>_VALOR`` no .env. Nunca registre o valor.
    """
    env = os.environ if env is None else env
    variavel = f"SECRET_{sufixo.upper().replace('-', '_')}"
    if valor := env.get(f"{variavel}_VALOR"):
        return valor
    from google.cloud import secretmanager  # importação tardia: só no GCP

    nome = f"projects/{env['PROJETO']}/secrets/{env[variavel]}/versions/latest"
    resposta = secretmanager.SecretManagerServiceClient().access_secret_version(name=nome)
    return resposta.payload.data.decode("utf-8")


def caminho_landing(fonte: str, objeto: str, batch_id: str, dt_carga: date, parte: int = 1) -> str:
    """Caminho padrão: <fonte>/<objeto>/dt_carga=AAAA-MM-DD/batch_id=<id>/part-NNNN.jsonl (UTC)."""
    particao = f"dt_carga={dt_carga:%Y-%m-%d}/batch_id={batch_id}"
    return f"{fonte}/{objeto}/{particao}/part-{parte:04d}.jsonl"


def gravar_landing(
    amb: Ambiente, objeto: str, batch_id: str, registros: Iterable[Mapping[str, Any]]
) -> str:
    """Grava os registros brutos em JSON Lines na landing da marca. A landing é imutável."""
    from google.cloud import storage  # importação tardia: só no GCP

    caminho = caminho_landing(amb.fonte, objeto, batch_id, datetime.now(UTC).date())
    conteudo = "".join(json.dumps(r, ensure_ascii=False, default=str) + "\n" for r in registros)
    blob = storage.Client(project=amb.projeto).bucket(amb.bucket_landing).blob(caminho)
    # if_generation_match=0: falha se o arquivo já existir (nunca sobrescreve)
    blob.upload_from_string(conteudo, content_type="application/x-ndjson", if_generation_match=0)
    return f"gs://{amb.bucket_landing}/{caminho}"
