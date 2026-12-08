# esteira-cicd

Laboratório de uma plataforma de ingestão no GCP com GitHub Actions e Terraform. Cada ingestão é **uma pasta com um contrato**: o engenheiro escreve a extração do jeito que quiser, preenche um manifesto (`ingestao.yaml`) e abre um PR. A esteira cria a infraestrutura, gera a imagem e implanta em hml e prd, **só para o que mudou**.

## Subir uma ingestão nova

Siga o **[guia: como subir uma nova ingestão](docs/guia-nova-ingestao.md)**. Em resumo:

```bash
git checkout -b feat/ingestao-<fonte>
cp -r ingestion/batch/_template ingestion/batch/lab/<fonte>
# código, ingestao.yaml, schemas/<tabela>.json, docs/fontes/lab/<fonte>.md, governance/contratos/lab/<dominio>/<fonte>/
uv run ruff format . && uv run ruff check . && uv run pytest
git push -u origin feat/ingestao-<fonte>   # PR: CI + plan comentado → merge → CD implanta em hml
```

```
ingestion/batch/<marca>/<fonte>/
├── (seu código)
├── ingestao.yaml          manifesto: o único arquivo de "infra" que você escreve
├── schemas/<tabela>.json  colunas de cada tabela bronze
├── Dockerfile             a partir do template
├── requirements.txt       versões fixas
└── tests/                 recomendado
```

## O que a plataforma faz

```
PR    ─► CI: ruff · contrato de TODAS as ingestões · pre-commit · testes + docker build SÓ das alteradas
      ─► Terraform: fmt · validate · tflint · plan de hml e prd comentado no PR
merge ─► CD: build + push SÓ das alteradas (ingestao-<marca>, tag = SHA)
      ─► hml: terraform apply + troca a imagem SÓ dos Jobs alterados
à mão ─► prd (Run workflow + implantar_prd, só PRD_APROVADORES): apply + cópia da MESMA imagem
```

- **O CD nunca executa uma ingestão.** Execução: `gcloud run jobs execute conector-<fonte>-<marca>` (ou um orquestrador).
- **Rodar de novo não duplica:** a carga é idempotente (`MERGE` pela chave, no `carga_bigquery.py` do template).
- **Para cada `ingestao.yaml`, o Terraform cria:** dataset `<marca>_bronze_<fonte>`, as tabelas (schema + colunas técnicas, partição em `_ingested_at`), os secrets vazios e o Cloud Run Job `conector-<fonte>-<marca>`, que roda como `sa-<marca>-ingest`.
- **Por marca:** `sa-<marca>-ingest`, bucket `esteira-cicd-<amb>-<marca>-landing` e repositório de imagens `ingestao-<marca>`.

## Ambientes

| Ambiente | Projeto GCP | Deploy |
|---|---|---|
| hml | `esteira-cicd-hml` | Automático, a cada merge na `main` |
| prd | `esteira-cicd-prd` | À mão, por quem está em `PRD_APROVADORES`; só as ingestões com `ambientes: [hml, prd]` |

## Estrutura

| Caminho | O quê |
|---|---|
| `ingestion/batch/_template/` | Template e contrato (Dockerfile, manifesto, `plataforma.py`, `carga_bigquery.py`) |
| `ingestion/batch/<marca>/<fonte>/` | As ingestões |
| `infra/terraform/` | Módulos `marca`, `ingestao` e `plataforma`; ambientes `envs/hml` e `envs/prd` |
| `infra/scripts/detectar_ingestoes.py` | Quais ingestões um conjunto de commits alterou |
| `infra/scripts/bootstrap/` | O que fica fora do Terraform: federação, SAs do pipeline, papéis de projeto |
| `tests/` | Contrato das ingestões e detecção de mudanças (descobrem as ingestões sozinhos) |
| `docs/` | [Guia de nova ingestão](docs/guia-nova-ingestao.md), [a esteira por dentro](docs/infraestrutura-e-cicd.md), modelos de fonte e runbook |
| `governance/` | Contratos de dados por marca, domínio e fonte |
| `.github/workflows/` | `ci.yml`, `terraform.yml`, `cd-ingestao.yml`, `_deploy.yml` |

## Ferramentas

```bash
uv sync --all-packages             # ruff, pytest, pre-commit
uv run pre-commit install          # liga as verificações a cada commit
uv run pre-commit run --all-files  # roda as mesmas verificações no repositório inteiro, como o CI
```

O pre-commit roda o ruff (lint e formatação), o nbstripout (saída de notebooks), o gitleaks (segredos), o bloqueio de arquivos de dados (`.csv`, `.parquet` etc., por LGPD) e verificações gerais de arquivo: YAML e TOML válidos, arquivo novo acima de 500 KB, marcador de conflito, espaço no fim da linha e quebra de linha no fim do arquivo. A lista completa está no [.pre-commit-config.yaml](.pre-commit-config.yaml).

No commit, ele olha só os arquivos que entram no commit; com `--all-files`, olha todos. Algumas verificações (ruff, nbstripout, espaços e fim de linha) **corrigem o arquivo sozinhas** e mesmo assim falham: confira a mudança, rode `git add` e repita.
