# esteira-cicd

Lab de plataforma de ingestão no GCP com GitHub Actions. Cada ingestão é uma **pasta com um
contrato**: o engenheiro escreve o código do jeito que quiser e a plataforma cuida de
infraestrutura, imagem e deploy em hml e prd.

## Nova ingestão: o que o engenheiro faz

Terminou o código? Então:

1. **Copie `ingestoes/_template/`** para `ingestoes/<nome>/` e coloque o seu código lá dentro
   (API, banco, arquivo: estrutura livre).
2. **Preencha o `ingestao.yaml`**: nome, descrição, domínio, dono, tabelas e, se precisar,
   recursos e variáveis.
3. **Crie `schemas/<tabela>.json`** para cada tabela (só as colunas do seu dado).
4. **Ajuste o `Dockerfile`** se precisar (driver de banco, pacotes do sistema).
5. **Abra o PR.**

Ele **não escreve Terraform nem mexe em workflow**. O contrato completo está em
[ingestoes/_template/README.md](ingestoes/_template/README.md).

```
ingestoes/<nome>/
├── (seu código)
├── ingestao.yaml       manifesto: o único arquivo de "infra"
├── schemas/<tabela>.json
├── Dockerfile          a partir do template
├── requirements.txt
└── tests/              recomendado
```

## O que a plataforma faz

```
PR ─► CI: ruff · contrato de todos os manifestos · testes + docker build SÓ das ingestões alteradas
         · terraform plan (hml): mostra o que o merge vai criar/alterar
merge ─► CD: detecta ingestões alteradas ─► build + push SÓ delas (tag = SHA, versão embutida)
         ─► hml: terraform apply + troca a imagem dos Jobs alterados
         ─► aprovação ─► prd: o mesmo, com as MESMAS imagens
```

- **O CD nunca executa Jobs.** Execução é do orquestrador; neste lab, o workflow
  **Executar ingestão** (`workflow_dispatch`: ambiente, ingestão, data de referência).
- **Idempotência por `DATA_REFERENCIA`.** As tabelas são particionadas por `_data_referencia`,
  e a carga substitui a partição. Rodar de novo a mesma data não duplica dados.
- **Para cada `ingestao.yaml`, o Terraform cria:** SA `ing-<nome>`, dataset `bronze_<nome>`,
  tabelas (schema + colunas `_...` da plataforma), permissões e o Cloud Run Job
  `ingestao-<nome>`. A imagem do Job é do CD (`ignore_changes`).

| Ingestão | Estilo do código | Fonte | Carga |
|---|---|---|---|
| `swapi` | Módulos (`cliente`, `transformar`, `main`) | API pública paginada | Snapshot diário |
| `thelook` | Script único + `consulta.sql` | "Banco" (BigQuery público) | Incremental D-1 |

## Ambientes

| Ambiente | Projeto GCP | Gate | WIF aceita |
|---|---|---|---|
| hml | `esteira-cicd-hml` (também hospeda o Artifact Registry) | automático | qualquer workflow do repo |
| prd | `esteira-cicd-prd` (lê as imagens do AR de hml) | aprovação manual | só jobs no environment `prd` (`repository_id` + `environment == 'prd'`) |

## Estrutura da plataforma

| Caminho | O quê |
|---|---|
| `ingestoes/_template/` | Template e contrato (Dockerfile, manifesto de exemplo, `carga_bigquery.py`) |
| `tests/` | Contrato dos manifestos e detecção de mudanças (descobrem as ingestões sozinhos) |
| `infra/terraform/ingestoes.tf` | Descobre os manifestos e chama o módulo `ingestao` para cada um |
| `infra/terraform/modules/ingestao/` | Tudo o que uma ingestão precisa num ambiente |
| `infra/scripts/detectar_ingestoes.py` | Quais ingestões um conjunto de commits alterou |
| `infra/bootstrap/bootstrap.sh` | Setup único por projeto: APIs, tfstate, AR, WIF, SA de deploy |
| `.github/workflows/` | `ci.yml`, `cd.yml`, `_deploy.yml` (por ambiente), `executar.yml` |

## Bootstrap de um projeto novo

```bash
PROJECT_ID=<projeto> GITHUB_REPO=RyanKologeski/esteira-cicd ./infra/bootstrap/bootstrap.sh

# prd: sem AR próprio (lê o de hml) e WIF restrita ao environment
PROJECT_ID=esteira-cicd-prd AR_PROJECT_ID=esteira-cicd-hml GITHUB_REPO=RyanKologeski/esteira-cicd \
  WIF_CONDITION="assertion.repository_id=='1480016344' && assertion.environment=='prd'" \
  ./infra/bootstrap/bootstrap.sh
```

A SA de deploy recebe `projectIamAdmin` **condicional**: ela só pode conceder
`roles/bigquery.jobUser`, que é o papel de projeto de que as SAs das ingestões precisam.
