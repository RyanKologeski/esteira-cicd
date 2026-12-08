# Do código à execução: a esteira por dentro

Como uma ingestão sai do repositório e passa a rodar no GCP. Para **escrever** uma ingestão, o [guia de nova ingestão](guia-nova-ingestao.md) basta. Este documento é para entender o que acontece depois do PR e para manter a esteira.

---

## 1. A ideia em um minuto

| Peça | O que é | Onde fica | Como chega ao GCP |
|---|---|---|---|
| **Ingestão** | O código que extrai os dados **e** o manifesto `ingestao.yaml` | `ingestion/batch/<marca>/<fonte>/` | No merge, o **CD ingestões** gera a imagem, o `terraform apply` cria ou atualiza Job, dataset e secrets, e a imagem do Job é trocada |
| **Infraestrutura da plataforma** | Marcas (SA, landing, repositório de imagens) e controle de cargas | `infra/terraform/` | No PR, o `plan` é comentado; no merge, o CD aplica |

O engenheiro **não escreve Terraform** para uma ingestão: o Terraform lê o `ingestao.yaml` de cada pasta. Os **valores** das credenciais são cadastrados à mão no Secret Manager e nunca passam pelo repositório.

```
 PR da ingestão ─► CI: contrato + testes e docker build SÓ dela ─► Terraform: plan comentado ─► merge
   ─► CD: build SÓ dela ─► terraform apply (hml) ─► troca a imagem SÓ do Job dela
   ─► (à mão, por PRD_APROVADORES) prd: apply + cópia da MESMA imagem + troca do Job

 execução: gcloud run jobs execute (ou um orquestrador) ─► o Job extrai, grava na landing,
           carrega a bronze sem duplicar e termina (0 = sucesso)
```

Três regras valem para tudo:

1. **Nada é criado à mão** no console. Tudo entra por PR (exceto o bootstrap, seção 7).
2. **O merge na `main` é a implantação**, e um merge não reconstrói, não reimplanta e não reexecuta as ingestões que não mudaram.
3. **O CD nunca executa uma ingestão.**

---

## 2. Ambientes

| Ambiente | Projeto GCP | Número | Deploy | Estado do Terraform |
|---|---|---|---|---|
| hml | `esteira-cicd-hml` | `458769230253` | Automático, a cada merge na `main` | `gs://esteira-cicd-hml-tfstate/envs/hml` |
| prd | `esteira-cicd-prd` | `945162401443` | À mão (*Run workflow* com `implantar_prd`), só por quem está em `PRD_APROVADORES` | `gs://esteira-cicd-prd-tfstate/envs/prd` |

Os buckets de estado são versionados (20 versões anteriores) e o backend `gcs` trava o estado, para dois `apply` nunca rodarem juntos.

---

## 3. Identidades

O GitHub se autentica no GCP pela **Workload Identity Federation**, sem chave guardada. Cada projeto tem o próprio pool (`github`) e provider (`esteira-cicd`), que só aceita tokens do repositório `RyanKologeski/esteira-cicd`.

| Identidade | Quem usa | Papéis | Quem pode assumir |
|---|---|---|---|
| `sa-cicd-plan` | `terraform plan` nos PRs | `viewer`, `iam.securityReviewer`, `bigquery.metadataViewer` no projeto; `storage.objectUser` no bucket do estado | Qualquer workflow do repositório |
| `sa-cicd-apply` | Build, `apply` e troca de imagem (CD) | Seção 3.1 | **Só** jobs no environment do GitHub com o nome do ambiente (`hml` ou `prd`), pelo *subject* imutável `repo:RyanKologeski@88587977/esteira-cicd@1480016344:environment:<amb>` |
| `sa-<marca>-ingest` | O Cloud Run Job da ingestão, enquanto roda | Landing e bronze da marca, secrets da marca, `controle_cargas` (só as linhas da marca); `bigquery.jobUser` no projeto | A `sa-cicd-apply` (`serviceAccountUser` **nesta** SA, módulo `marca`) |
| Orquestrador (futuro) | Executa o Job no horário | `run.jobsExecutorWithOverrides` no Job (`executores` no módulo `ingestao`) | — |

A permissão de **usar** a SA de execução é a trava de segurança: sem ela, quem pode criar Jobs não consegue rodar código com outra identidade.

### 3.1 Papéis da `sa-cicd-apply` por serviço

| Serviço | Recurso Terraform | Papel |
|---|---|---|
| Cloud Storage | `google_storage_bucket` | `roles/storage.admin` |
| BigQuery | `google_bigquery_dataset`, `google_bigquery_table`, `google_bigquery_row_access_policy` | `roles/bigquery.admin` |
| Secret Manager | `google_secret_manager_secret` | `roles/secretmanager.admin` |
| Artifact Registry | `google_artifact_registry_repository` | `roles/artifactregistry.admin` |
| Service accounts | `google_service_account`, `google_service_account_iam_member` | `roles/iam.serviceAccountAdmin` |
| Cloud Run | `google_cloud_run_v2_job` | `roles/run.admin` |

Um serviço novo (Pub/Sub, Composer, Dataproc...) começa por aqui: o papel entra no `PAPEIS_APPLY` do script de bootstrap, e a API, no `APIS`.

---

## 4. Os workflows

| Workflow | Quando | O que faz | Identidade |
|---|---|---|---|
| **CI** (`ci.yml`) | Todo PR e push na `main` | `ruff`, contrato de **todas** as ingestões, testes da plataforma, `pre-commit` em todos os arquivos (ruff, nbstripout, gitleaks, arquivos de dados, YAML/TOML, arquivos grandes; lista no `.pre-commit-config.yaml`). Detecta as ingestões alteradas e roda os testes e o `docker build` **só delas** | Nenhuma |
| **Terraform** (`terraform.yml`) | PR que toca `infra/terraform/`, um `ingestao.yaml` ou `schemas/` | `fmt`, `validate` e `tflint` de hml e prd; `plan` de cada ambiente comentado no PR e atualizado a cada push | `sa-cicd-plan` |
| **CD ingestões** (`cd-ingestao.yml`) | Push na `main` que toca `ingestion/batch/` ou `infra/terraform/`; ou *Run workflow* | Detecta as ingestões alteradas (no *Run workflow*: todas), build e push **só delas**, deploy de hml; prd só no *Run workflow* com `implantar_prd` | `sa-cicd-apply` |
| `_deploy.yml` | Chamado pelo CD, uma vez por ambiente | `plan` → (prd: bloqueia se o plano destruir algo) → `apply` → (prd: copia a imagem de hml, mesmo digest) → troca a imagem dos Jobs alterados → confere | `sa-cicd-apply` do ambiente |

A detecção é do `infra/scripts/detectar_ingestoes.py`: arquivo alterado em `ingestion/batch/<marca>/<fonte>/` seleciona `<marca>/<fonte>`. No CI, mudança em workflow, script ou template valida **todas**. No CD, `--ambiente prd` filtra só as ingestões com `prd` em `ambientes:`.

**Mudança só de configuração** (memória, timeout, variável no `ingestao.yaml`) não gera imagem nova: o `apply` atualiza o Job. **Mudança só de infraestrutura** roda o `apply` sem build.

### 4.1 Configuração do GitHub

| Item | Valor | Para quê |
|---|---|---|
| Variável `TF_CI_ATIVO` | `true` | Liga o `plan` no PR e o CD. Sem ela, os dois aparecem como *skipped* |
| Variável `PRD_CI_ATIVO` | `true` | Liga o `plan` de prd no PR e o deploy de prd |
| Variável `PRD_APROVADORES` | `RyanKologeski` | Logins (separados por vírgula) que podem implantar em prd. O job `Autorizar prd` confere quem disparou **e** quem clicou em *Re-run* |
| Environments `hml` e `prd` | Só a branch `main` | A `sa-cicd-apply` só aceita tokens desses environments: nada fora da `main` aplica |
| Proteção da `main` | PR obrigatório e o check *Lint, testes e segredos* verde | Ninguém faz push direto; o merge é a implantação |

---

## 5. O Terraform

```
infra/terraform/
├── .tflint.hcl
├── modules/
│   ├── marca/        SA de ingestão, bucket landing e repositório de imagens ingestao-<marca> de uma marca
│   ├── ingestao/     tudo de uma ingestão a partir do ingestao.yaml: dataset bronze, tabelas, secrets e Cloud Run Job
│   └── plataforma/   ops_ingestao.controle_cargas, com política de linhas por marca
└── envs/
    ├── hml/          main.tf (marcas e plataforma), ingestoes.tf (descobre os manifestos), outputs.tf
    └── prd/          os mesmos módulos; só as ingestões com prd em "ambientes:"
```

O `envs/<amb>/ingestoes.tf` descobre todos os `ingestion/batch/<marca>/<fonte>/ingestao.yaml` (`fileset` + `yamldecode`), filtra pelo ambiente e chama o módulo `ingestao` para cada um, com a chave `<marca>/<fonte>`:

| Recurso | Nome | Detalhe |
|---|---|---|
| Dataset bronze | `<marca>_bronze_<fonte>` | `prevent_destroy`; `dataEditor` para a `sa-<marca>-ingest` |
| Tabelas | uma por item de `tabelas:` | Schema de `schemas/<tabela>.json` + colunas técnicas, partição diária em `_ingested_at`, `prevent_destroy` |
| Secrets | `<marca>-<fonte>-<sufixo>` | **Vazios**, `prevent_destroy`; `secretAccessor` para a `sa-<marca>-ingest` |
| Cloud Run Job | `conector-<fonte>-<marca>` | SA da marca, recursos e variáveis do manifesto, `deletion_protection` |

**O Job é do Terraform, a imagem é do CD.** O Job nasce com uma imagem *placeholder*, e o Terraform ignora a imagem dali em diante (`lifecycle { ignore_changes = [...image] }`). Assim o revisor vê o Job no `plan` (SA, CPU, memória, timeout, variáveis) e o CD troca só a imagem, sem brigar com o `apply`. A versão vai **dentro** da imagem (`ARG VERSAO` → `ENV VERSAO`), para o CD não precisar mexer nas variáveis do Job.

**Plan no computador** (opcional, só leitura):

```bash
export GOOGLE_OAUTH_ACCESS_TOKEN=$(gcloud auth print-access-token)   # conta dona dos projetos
cd infra/terraform/envs/hml
terraform init
terraform plan -lock=false
```

**Nunca rode `terraform apply` no computador.** Se o apply do CD falhar, corrija num novo PR.

**Na revisão do plan, confira:** `destroy` ou `must be replaced` (recriar apaga o que havia no recurso); mudanças em recursos que o PR não deveria tocar (sinal de alteração pelo console); permissões concedidas a quem deveria recebê-las.

---

## 6. Produção (`prd`)

- `envs/prd` usa os mesmos módulos e a mesma descoberta, mas só cria as ingestões com `ambientes: [hml, prd]`.
- prd **nunca recebe build**: o CD copia a imagem do `ingestao-<marca>` de hml para o `ingestao-<marca>` de prd com o `crane`, confere que o digest é o mesmo e só então troca a imagem do Job. A `sa-cicd-apply` de prd lê o repositório de hml por `leitores_imagens` no módulo `marca` (em `envs/hml`).
- O deploy de prd roda **à mão**: Actions → **CD ingestões** → *Run workflow* com `implantar_prd` marcado. Ele reimplanta todas as ingestões em hml e, depois, em prd só as marcadas com prd.
- O deploy de prd **para antes do apply** se o plano destruir ou recriar qualquer recurso (`bloquear_destruicao`). Tirar uma ingestão ou um secret de prd é manual.

---

## 7. O que fica fora do Terraform

| Item | Como |
|---|---|
| APIs, bucket do estado, pool e provider da federação, `sa-cicd-plan` e `sa-cicd-apply` com os papéis | `bash infra/scripts/bootstrap/cicd_github_wif.sh <hml\|prd> --apply`, uma vez por projeto |
| Papéis de **projeto** da SA de cada marca (`roles/bigquery.jobUser`) | `bash infra/scripts/bootstrap/papeis_projeto_marca.sh <hml\|prd> <marca> --apply`, depois do primeiro apply que criou a SA |
| Valores dos secrets | À mão, no Secret Manager (`gcloud secrets versions add ...`) |
| Configuração do GitHub (variáveis, environments, proteção da `main`) | Settings do repositório (seção 4.1) |

Permissões **em um recurso** (bucket, dataset, secret, Job ou SA) ficam no Terraform, junto do recurso.

### 7.1 Do zero, num projeto novo

1. Crie o projeto GCP com faturamento e ajuste `NUMERO_PROJETO`/`PROJETO` no `cicd_github_wif.sh`, os `locals` de `envs/<amb>/main.tf`, o `backend` de `envs/<amb>/versions.tf` e os IDs nos workflows (`cd-ingestao.yml`, `terraform.yml`).
2. `bash infra/scripts/bootstrap/cicd_github_wif.sh hml --apply` e o mesmo para `prd` (prd antes do primeiro apply de hml: hml dá leitura das imagens à `sa-cicd-apply` de prd).
3. Configure o GitHub (seção 4.1).
4. PR → merge → o CD aplica hml. *Run workflow* com `implantar_prd` aplica prd.
5. `papeis_projeto_marca.sh` para cada marca, nos dois ambientes.

---

## 8. Convenções de nomes

| Recurso | Padrão | Exemplo |
|---|---|---|
| Pasta da ingestão | `ingestion/batch/<marca>/<fonte>/` | `ingestion/batch/lab/swapi/` |
| Bucket landing | `esteira-cicd-<ambiente>-<marca>-landing` | `esteira-cicd-hml-lab-landing` |
| Caminho na landing | `<fonte>/<objeto>/dt_carga=AAAA-MM-DD/batch_id=<id>/part-NNNN.<ext>` | `swapi/pessoas/dt_carga=2026-12-07/batch_id=.../part-0001.jsonl` |
| Dataset bronze | `<marca>_bronze_<fonte>` | `lab_bronze_swapi` |
| SA de ingestão | `sa-<marca>-ingest` | `sa-lab-ingest` |
| Secret | `<marca>-<fonte>-<sufixo>` | `lab-swapi-api-token` |
| Repositório de imagens | `ingestao-<marca>` (hml e prd) | `ingestao-lab` |
| Imagem | `ingestao-<marca>/conector-<fonte>:<commit>` (`_` vira `-`) | `ingestao-lab/conector-swapi:3f2a1c9` |
| Cloud Run Job | `conector-<fonte>-<marca>` (`_` vira `-`) | `conector-swapi-lab` |

Todo recurso leva os rótulos `ambiente`, `marca`, `dominio`, `pipeline` e `dono`. Os jobs do BigQuery também (`plataforma.rotulos()` no template).

---

## 9. Problemas comuns

| Sintoma | Causa provável | O que fazer |
|---|---|---|
| Plan e CD aparecem como *skipped* | Variável `TF_CI_ATIVO` ausente | Seção 4.1 |
| Plan ou CD falham na autenticação | Provider da federação ou vínculo `workloadIdentityUser` | Rodar de novo o `cicd_github_wif.sh`; o CD só autentica em jobs com `environment:` |
| `Permission ... denied` no apply | A `sa-cicd-apply` não tem o papel do serviço | Seção 3.1 |
| `iam.serviceaccounts.actAs` denied | A `sa-cicd-apply` não pode usar a SA da marca | `implantadores` no módulo `marca` |
| `SERVICE_DISABLED` | API não habilitada | `APIS` no `cicd_github_wif.sh` |
| `plan`: "'fonte' deve ser igual ao nome da pasta" ou "a marca ... não está cadastrada" | Manifesto fora do contrato | Corrigir o `ingestao.yaml`; `uv run pytest` aponta o mesmo erro antes do PR |
| Execução: `Access Denied ... bigquery.jobs.create` | SA da marca sem `bigquery.jobUser` | `papeis_projeto_marca.sh` |
| Execução: `NotFound` em `.../versions/latest` | Secret ainda sem valor | Cadastrar a versão |
| Build: "o repositório ingestao-<marca> não existe em hml" | Marca não cadastrada | Guia, seção 9 |
| `Autorizar prd` falha | Quem disparou não está em `PRD_APROVADORES` | Variável do repositório |
| `Instance cannot be destroyed` | Proteção em recurso de dados | Destruir dados exige decisão explícita, num PR próprio |
| `Error acquiring the state lock` | Outro plan ou apply rodando | Esperar |
