# esteira-cicd

Lab de esteira CI/CD de ponta a ponta no GCP com GitHub Actions:
**PR → CI → merge → build da imagem → Artifact Registry → Terraform (GCS + BigQuery) → Cloud Run Job → smoke test**.

Autenticação GitHub → GCP por **Workload Identity Federation** (OIDC). Nenhuma chave JSON de service account.

## Fluxo

```
Pull request ──► CI: ruff · pytest · terraform fmt/validate · docker build · terraform plan (hml)

push na main ──► CD:
                 build ─► imagem :<sha> no Artifact Registry (uma vez só)
                   └─► deploy hml (_deploy.yml, environment "hml")
                         terraform apply ─► bucket, dataset, tabela, SA do job
                         gcloud run jobs deploy ─► job-esteira-hml com a imagem :<sha>
                         gcloud run jobs execute --wait
                         smoke test ─► existe linha no BigQuery com versao = <sha>
                   └─► deploy prd (environment "prd": aprovação manual, só branch main)
                         mesmos passos, no projeto esteira-cicd-prd, com a MESMA imagem :<sha>
```

## Ambientes

| Ambiente | Projeto GCP | Gate | WIF aceita |
|---|---|---|---|
| hml | `esteira-cicd-hml` (também hospeda o Artifact Registry) | automático | qualquer workflow do repo |
| prd | `esteira-cicd-prd` (lê a imagem do AR de hml) | aprovação manual | só jobs no environment `prd` (`repository_id` + `environment == 'prd'`) |

## Estrutura

| Caminho | O quê |
|---|---|
| `app/` | Job Python: grava um JSON no bucket e uma linha no BigQuery por execução |
| `Dockerfile` | Imagem do job (python:3.13-slim, usuário não-root) |
| `infra/bootstrap/bootstrap.sh` | Setup único por projeto: APIs, bucket do tfstate, Artifact Registry, WIF, SA de deploy |
| `infra/terraform/` | Recursos por ambiente; state em `gs://<projeto>-tfstate/<ambiente>` |
| `infra/terraform/envs/<ambiente>.tfvars` | Valores de cada ambiente |
| `.github/workflows/ci.yml` | CI (PR e push) |
| `.github/workflows/cd.yml` | CD (push na main): build uma vez + promoção pelos ambientes |
| `.github/workflows/_deploy.yml` | Workflow reutilizável de deploy de um ambiente |

## Configuração no GitHub

Variáveis do repositório: `GCP_REGION`, `AR_PROJECT_ID`, `AR_REPO`, `WIF_PROVIDER`, `DEPLOY_SA`,
`GCP_PROJECT_ID`, `TFSTATE_BUCKET` (as quatro últimas servem ao `terraform plan` do CI).

Variáveis de cada GitHub Environment (`hml`, depois `prd`): `GCP_PROJECT_ID`, `WIF_PROVIDER`,
`DEPLOY_SA`, `TFSTATE_BUCKET`.

## Novo projeto / ambiente

```bash
PROJECT_ID=<projeto> GITHUB_REPO=RyanKologeski/esteira-cicd ./infra/bootstrap/bootstrap.sh

# prd: sem AR próprio (lê o de hml) e WIF restrita ao environment
PROJECT_ID=esteira-cicd-prd AR_PROJECT_ID=esteira-cicd-hml GITHUB_REPO=RyanKologeski/esteira-cicd \
  WIF_CONDITION="assertion.repository_id=='1480016344' && assertion.environment=='prd'" \
  ./infra/bootstrap/bootstrap.sh
```

O script imprime os valores para as variáveis do GitHub Environment.

## Rodar local

```bash
pip install -r requirements-dev.txt
ruff check . && ruff format --check . && pytest
```

## Ingestões

| Ingestão | Fonte | Destino (bronze) | Job |
|---|---|---|---|
| `swapi` | https://swapi.dev (`/people`, `/planets`) | `swapi_<amb>.pessoas`, `swapi_<amb>.planetas` | `job-swapi-<amb>` |

Bronze é **append por execução**: cada carga grava todos os registros com `_execucao_id`,
`_versao` (SHA) e `_ingerido_em`, mais o `payload_json` original. Deduplicar (último
`_ingerido_em` por `url`) é papel da camada silver.

### Checklist: nova ingestão

1. **Código** em `ingestoes/<nome>/`: `main.py` (entrypoint, configurado só por variáveis de
   ambiente), `requirements.txt`, `Dockerfile` (build a partir da raiz) e `tests/`.
   Rodar local com `DRY_RUN=true python -m ingestoes.<nome>.main`.
2. **Infra** em `infra/terraform/<nome>.tf`: dataset, tabelas (schema versionado), service
   account **dedicada** com acesso só ao próprio dataset, e `output`s do dataset e da SA.
3. **CI** (`ci.yml`): linha nova na matrix do job `docker`. Dependências em `requirements-dev.txt`.
4. **CD** (`cd.yml`): linha nova na matrix do `build`.
5. **Deploy** (`_deploy.yml`): incluir os outputs novos no loop do `terraform apply`, um passo
   `Job <nome>: deploy + execução` e o smoke test das tabelas.
6. PR → CI verde + `terraform plan` mostrando só os recursos novos → merge → hml → aprovação → prd.
