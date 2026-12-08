# Guia: como subir uma nova ingestão

O passo a passo completo para colocar uma fonte nova na plataforma: **quais arquivos criar, quais editar, o que não tocar** e o que a esteira de CI/CD faz depois. Vale para qualquer tipo de fonte (API, banco, arquivo). As regras vêm do contrato de ingestão.

> **Em uma frase:** uma ingestão nova é **uma pasta** em `ingestion/batch/<marca>/<fonte>/` e **um PR**. Você não escreve Terraform, não mexe em workflow e não cria nada no console do GCP: a esteira cria tudo a partir do `ingestao.yaml`.

---

## 1. Checklist (para imprimir)

| # | O quê | Onde | Ação |
|---|---|---|---|
| 1 | Branch | `feat/ingestao-<fonte>` | Criar |
| 2 | Pasta da ingestão (copiada do template) | `ingestion/batch/<marca>/<fonte>/` | Criar |
| 3 | Manifesto | `ingestion/batch/<marca>/<fonte>/ingestao.yaml` | Criar (editar o do template) |
| 4 | Schema de cada tabela bronze | `ingestion/batch/<marca>/<fonte>/schemas/<tabela>.json` | Criar |
| 5 | Código da extração | `ingestion/batch/<marca>/<fonte>/` (estrutura livre) | Criar |
| 6 | Imagem | `ingestion/batch/<marca>/<fonte>/Dockerfile` | Editar só se precisar |
| 7 | Dependências com versão fixa | `ingestion/batch/<marca>/<fonte>/requirements.txt` | Editar |
| 8 | Testes com dados inventados | `ingestion/batch/<marca>/<fonte>/tests/` | Criar (recomendado) |
| 9 | README da ingestão (como rodar, variáveis) | `ingestion/batch/<marca>/<fonte>/README.md` | Criar |
| 10 | Mapeamento da fonte | `docs/fontes/<marca>/<fonte>.md` | Criar (**obrigatório**, o CI confere) |
| 11 | Contrato de dados com classificação LGPD | `governance/contratos/<marca>/<dominio>/<fonte>/<objeto>.yaml` | Criar (**a pasta é obrigatória**, o CI confere) |
| 12 | Runbook | `docs/runbooks/<marca>/<fonte>.md` | Criar antes de ir para prd |
| 13 | PR | GitHub | Abrir, conferir CI e `terraform plan` |
| 14 | Valor dos secrets | Secret Manager | Depois do merge, pela pessoa responsável pelo acesso |
| 15 | Teste de execução em hml | `gcloud run jobs execute` | Depois do merge |

**Não entram no seu PR:** `infra/terraform/`, `.github/workflows/`, `pyproject.toml`/`uv.lock` da raiz, `ingestion/batch/_template/` e as pastas de outras ingestões.

---

## 2. O que a esteira cria por você (e o que não cria)

A esteira **não cria "tudo sempre"**. Ela cria o que o `ingestao.yaml` descreve, e só reconstrói o que mudou.

### 2.1 Criado por ingestão, a partir do `ingestao.yaml`

| Recurso | Nome | Quando é criado | Depende de |
|---|---|---|---|
| Dataset bronze | `<marca>_bronze_<fonte>` | Sempre (toda ingestão tem um) | — |
| Tabelas bronze | uma por item de `tabelas:` | Só as listadas | `schemas/<tabela>.json` |
| Secrets (**vazios**) | `<marca>-<fonte>-<sufixo>` | Só se houver `segredos:` | — |
| Cloud Run Job | `conector-<fonte>-<marca>` (`_` vira `-`) | Sempre | `recursos:` e `variaveis:` |
| Imagem Docker | `conector-<fonte>:<commit>` no repositório da marca, `ingestao-<marca>` (hml; em prd, uma cópia da mesma imagem) | Só quando um arquivo da pasta mudou | `Dockerfile` |
| Permissões | `dataEditor` no dataset e `secretAccessor` nos secrets para a `sa-<marca>-ingest` | Junto com o recurso | — |

### 2.2 Já existe e **não** é criado pela sua ingestão

| Recurso | Por quê |
|---|---|
| Bucket landing `esteira-cicd-<ambiente>-<marca>-landing` | É **da marca**, compartilhado por todas as fontes dela. Sua ingestão grava em `<fonte>/...` dentro dele |
| Service account `sa-<marca>-ingest` | É da marca. O Job roda com ela |
| Repositório de imagens `ingestao-<marca>` | É **da marca**, em hml e em prd. Guarda as imagens de todas as ingestões dela |
| Tabela `ops_ingestao.controle_cargas` | Da plataforma, compartilhada |

**A sua ingestão é a primeira de uma marca?** (ex.: a primeira da marca `outra`.) Então a marca ainda não tem a service account nem o bucket landing, e o seu PR vai falhar no `plan` com a mensagem "a marca 'outra' não está cadastrada neste ambiente". Antes do seu PR, a marca precisa ser cadastrada na infraestrutura, num PR separado, feito por quem cuida da pasta `infra/terraform/`. O passo a passo está na [seção 9](#9-primeira-ingestão-de-uma-marca-cadastrar-a-marca).

### 2.3 Só o que mudou

| O que você mudou | O que a esteira faz |
|---|---|
| Código, `Dockerfile` ou `requirements.txt` | Reconstrói **só a sua** imagem e troca a imagem **só do seu** Job |
| Só `recursos:` ou `variaveis:` | Sem imagem nova: o `terraform apply` atualiza o Job |
| Tabela nova em `tabelas:` | O `apply` cria a tabela |
| Outra ingestão | Nada acontece com a sua |

**O CD nunca executa a ingestão.** Quem executa é o orquestrador, quando houver um, ou você, à mão (`gcloud run jobs execute`).

---

## 3. Passo a passo

### 3.1 Criar a branch e copiar o template

```bash
git checkout main && git pull
git checkout -b feat/ingestao-<fonte>
mkdir -p ingestion/batch/<marca>
cp -r ingestion/batch/_template ingestion/batch/<marca>/<fonte>
```

`<fonte>`: snake_case minúsculo, começando por letra, até 31 caracteres (ex.: `protheus_sx`, `swapi`). **O nome da pasta é o nome da fonte para sempre**: ele entra no nome do dataset, do Job, dos secrets e das imagens. Trocar depois significa recriar a infraestrutura.

O que vem do template:

| Arquivo | O que fazer |
|---|---|
| `ingestao.yaml` | Preencher (3.2) |
| `schemas/exemplo.json` | Renomear para `schemas/<tabela>.json` e preencher (3.3) |
| `main.py` | Esqueleto: trocar pelo seu fluxo (3.4) |
| `plataforma.py` | Variáveis do Job, `batch_id`, rótulos, secrets e landing. Usar como está |
| `carga_bigquery.py` | Colunas técnicas e `MERGE` idempotente. Usar como está |
| `Dockerfile`, `.dockerignore`, `requirements.txt` | Ajustar se precisar (3.5) |
| `tests/` | Adaptar aos seus testes (3.6) |
| `README.md` | **Substituir** pelo README da sua ingestão |

### 3.2 Preencher o `ingestao.yaml`

É o **único arquivo de infraestrutura** que você escreve. Exemplo completo:

```yaml
fonte: protheus_sx             # = nome da pasta da fonte
nome_exibicao: Protheus SX     # opcional
marca: lab                 # = nome da pasta da marca
descricao: Cadastros e movimentos do Protheus (SQL Server)
dominio: financeiro            # área dona do dado, em snake_case
dono: engenharia-dados         # rótulo de custo, [a-z0-9_-]
ambientes: [hml]               # [hml] enquanto testa; [hml, prd] quando estiver pronta (seção 5)

tabelas:                       # cada uma exige schemas/<nome>.json
  - nome: titulos_receber
    descricao: Títulos a receber (SE1)
  - nome: clientes
    descricao: Cadastro de clientes (SA1)

segredos:                      # viram lab-protheus_sx-db-usuario e lab-protheus_sx-db-senha
  - db-usuario
  - db-senha

recursos:                      # opcional; abaixo, os valores padrão
  cpu: "1"
  memoria: 512Mi
  timeout: 3600s
  tentativas: 0                # retries do Cloud Run
  tasks: 1                     # contêineres por execução
  paralelismo: 1

variaveis:                     # opcional: configuração NÃO secreta
  DB_HOST: protheus.exemplo.invalid
  DB_NOME: PROTHEUS

rede: privada                  # opcional: o banco só responde na rede interna (VPN)
```

| Campo | Obrigatório | Regra |
|---|---|---|
| `fonte` | Sim | Igual ao nome da pasta da fonte |
| `marca` | Sim | Igual ao nome da pasta da marca. A marca precisa estar cadastrada (seção 9) |
| `descricao` | Sim | Não pode ser vazia |
| `dominio` | Sim | Área dona do dado, em snake_case (ex.: `comercial`, `financeiro`, `pessoas`, `pesquisas`) |
| `dono` | Sim | `[a-z0-9_-]`, até 63 caracteres |
| `ambientes` | Sim | `[hml]` (só hml, em desenvolvimento) ou `[hml, prd]` (pronta para prd). hml está sempre na lista: prd recebe a imagem testada em hml. Toda ingestão nova começa com `[hml]` |
| `tabelas` | Sim | Lista de `{nome, descricao}`, nome em snake_case. **Pode ser `[]`** enquanto a fonte está em mapeamento |
| `nome_exibicao` | Não | Usado nas descrições |
| `segredos` | Não | Sufixos em `[a-z0-9-]` (ex.: `api-token`). Só o **nome**: o valor nunca vai para o repositório |
| `recursos` | Não | Só `cpu`, `memoria`, `timeout`, `tentativas`, `tasks`, `paralelismo` |
| `variaveis` | Não | `MAIUSCULAS_COM_UNDERLINE`. Nomes reservados (abaixo) são recusados |
| `rede` | Não | `privada` quando a fonte só responde na rede interna (ex.: banco on-premises pela VPN). O Job sai pela sub-rede do ambiente, só para faixas privadas. Sem o campo, sai pela internet |

Qualquer campo fora dessa lista faz o CI falhar.

**Nomes reservados em `variaveis:`:** `PROJETO`, `AMBIENTE`, `MARCA`, `FONTE`, `DOMINIO`, `DONO`, `DATASET_BRONZE`, `BUCKET_LANDING`, `VERSAO` e tudo que começa com `SECRET_` ou `CLOUD_RUN_`.

**Os valores de `variaveis:` são os mesmos em hml e prd.** Se uma configuração muda por ambiente, ela não pode ir no manifesto: fale com a plataforma.

**Quando mudar `recursos`:**

| Situação | Ajuste |
|---|---|
| Extração demora mais de 1 hora | `timeout` (ex.: `7200s`) |
| Falta de memória (`OOMKilled` no log) | `memoria` (ex.: `2Gi`) e, se preciso, `cpu` |
| Vários objetos independentes, para rodar em paralelo | `tasks` = número de partes e `paralelismo`; o código divide o trabalho por `CLOUD_RUN_TASK_INDEX` |
| Falhas transitórias da fonte | `tentativas` (só é seguro porque a carga é idempotente, regra 5) |

### 3.3 Criar `schemas/<tabela>.json`

Um arquivo por item de `tabelas:`, no formato de schema do BigQuery, **só com as colunas do seu dado**:

```json
[
  {"name": "id", "type": "STRING", "mode": "REQUIRED", "description": "Identificador do título na origem"},
  {"name": "valor", "type": "NUMERIC", "mode": "NULLABLE", "description": "Valor do título"},
  {"name": "atualizado_em", "type": "TIMESTAMP", "mode": "REQUIRED", "description": "Data de alteração na origem (UTC)"}
]
```

| Regra | Detalhe |
|---|---|
| Nomes | snake_case, sem acento, começando por letra |
| Reservados | Nada começando com `_`, nem `cod_empresa` ou `payload` |
| Tipos | `STRING`, `INT64`/`INTEGER`, `FLOAT64`, `NUMERIC`, `BIGNUMERIC`, `BOOL`, `TIMESTAMP`, `DATE`, `DATETIME`, `TIME`, `JSON`, `BYTES`, `GEOGRAPHY`, `RECORD`/`STRUCT` |
| Descrição | Preencha todas: viram a documentação da tabela |

A plataforma acrescenta sozinha as colunas técnicas (`_ingested_at`, `_source`, `_ingestion_mode`, `_batch_id`, `_op`, `cod_empresa`) e particiona a tabela por dia de `_ingested_at`.

> **Pense bem no schema antes do merge.** Depois que a tabela existe, só dá para **acrescentar colunas `NULLABLE`**. Trocar tipo, remover ou renomear coluna, ou criar coluna `REQUIRED` exige recriar a tabela, e a tabela bronze é protegida contra remoção: precisa de um PR da plataforma. Enquanto o schema não estiver estável, deixe a tabela fora de `tabelas:`.

### 3.4 Escrever o código

O código é **livre**: um script ou vários módulos, do jeito que você achar melhor. A plataforma só exige o contrato:

| # | Regra | Como cumprir |
|---|---|---|
| 1 | A pasta tem `ingestao.yaml`, `Dockerfile`, `requirements.txt` e `schemas/` de cada tabela | Seções 3.2, 3.3 e 3.5 |
| 2 | A imagem roda e **termina**: `0` = sucesso, outro código = falha | `sys.exit(main())`. Nunca engula exceção e saia com 0 |
| 3 | Toda configuração vem de **variáveis de ambiente** | Nada de URL, tenant ou projeto fixo no código |
| 4 | O bruto vai **primeiro para a landing**, depois para a bronze. Só grava em `BUCKET_LANDING` e `DATASET_BRONZE` | `gravar_landing()` do `plataforma.py` |
| 5 | **Idempotente**: rodar de novo o mesmo período não duplica | `mesclar()` do `carga_bigquery.py` (`MERGE` pela chave) |
| 6 | Preenche as colunas técnicas | `colunas_tecnicas()` do `carga_bigquery.py` |

**Variáveis que o Job entrega ao seu código:**

| Variável | Exemplo em hml |
|---|---|
| `PROJETO` | `esteira-cicd-hml` |
| `AMBIENTE` | `hml` |
| `MARCA`, `FONTE`, `DOMINIO`, `DONO` | `lab`, `protheus_sx`, `financeiro`, `engenharia-dados` |
| `DATASET_BRONZE` | `lab_bronze_protheus_sx` |
| `BUCKET_LANDING` | `esteira-cicd-hml-lab-landing` |
| `SECRET_<SUFIXO>` | `SECRET_DB_SENHA=lab-protheus_sx-db-senha` (o **nome** do secret) |
| `VERSAO` | SHA do commit (vem da imagem) |
| `CLOUD_RUN_TASK_INDEX`, `CLOUD_RUN_TASK_COUNT`, `CLOUD_RUN_EXECUTION` | Do Cloud Run |
| as de `variaveis:` | `DB_HOST`, `DB_NOME` |

`Ambiente.ler()` do `plataforma.py` lê todas as da plataforma. Para ler um secret: `segredo("db-senha")`, que busca o valor no Secret Manager pelo nome em `SECRET_DB_SENHA`.

**Landing:** o caminho é `gs://<BUCKET_LANDING>/<fonte>/<objeto>/dt_carga=AAAA-MM-DD/batch_id=<id>/part-NNNN.<ext>` (UTC). O arquivo é imutável (`gravar_landing()` falha se já existir). Grave como a fonte entregou: renomear, converter e filtrar é trabalho da silver (Dataform).

**Formato na landing, pelo tipo de fonte:**

| Fonte | Formato | Por quê |
|---|---|---|
| Banco de dados (SQL Server, Oracle, PostgreSQL...) | **Parquet**, de preferência um arquivo por objeto e execução  | Preserva os tipos da origem (inteiro, data, data e hora) e é carregado direto na bronze |
| API REST | JSON Lines (`.jsonl`), com o JSON como a API devolveu | Guarda o bruto sem interpretação; a estrutura pode mudar sem aviso |

**Idempotência:** escolha a chave no `mesclar()`:

| Você quer na bronze | `chave` | `atualizar` |
|---|---|---|
| Histórico de versões (recomendado) | `["id", "atualizado_em"]` | `False` |
| Só a foto atual de cada registro | `["id"]` | `True` |

Outras formas também valem (sobrescrever a partição, marca d'água na `controle_cargas`), desde que **rodar duas vezes o mesmo período dê o mesmo resultado**. É o primeiro ponto conferido na revisão.

**Incremental:** o que buscar em cada execução (tudo, desde uma data, desde a última carga) é decisão do seu código. Quem executa pode trocar variáveis numa execução (ex.: `gcloud run jobs execute ... --update-env-vars=DESDE=2026-12-01`).

**Código reaproveitado:** se quiser usar um módulo de outra ingestão (retry HTTP, log JSON...), **copie** para dentro da sua pasta. Não instale de fora: cada imagem depende só da própria pasta.

### 3.5 `Dockerfile`, `requirements.txt` e `.dockerignore`

- `requirements.txt`: todas as dependências, **com versão fixa** (`pacote==x.y.z`). O CI e a imagem instalam só a partir dele.
- `Dockerfile`: o do template serve para Python puro. Ajuste se precisar de pacote do sistema (ex.: driver ODBC para SQL Server). **Mantenha:**
  - `ARG VERSAO` e `ENV ... VERSAO=${VERSAO}` (o CI recusa sem eles);
  - o usuário sem root (`USER app`);
  - um `CMD` que roda a extração e termina.
- O build usa **só a sua pasta** como contexto: nada fora dela entra na imagem.
- `.dockerignore`: já tira `tests/` e `.env`. Acrescente pastas de dados locais, se houver.

### 3.6 Testes

Em `ingestion/batch/<marca>/<fonte>/tests/`, com **dados inventados** (nunca dados reais, nem mascarados). Teste a sua lógica: paginação, montagem dos registros, divisão por task, tratamento de erro da fonte. Não precisa testar o manifesto: o teste de contrato da raiz faz isso sozinho.

### 3.7 Documentação e governança

| Arquivo | Conteúdo | Obrigatório |
|---|---|---|
| `docs/fontes/<marca>/<fonte>.md` | Acesso, autenticação, limites, objetos, paginação, campo de alteração, exclusões, volume (modelo: `docs/fontes/_modelo.md`) | Sim, o CI confere |
| `governance/contratos/<marca>/<dominio>/<fonte>/<objeto>.yaml` | Um por objeto: campos, tipos, dono, frequência, chave e **classificação LGPD de cada campo** (modelo: `governance/contratos/_modelo.yaml`) | Sim, a pasta é conferida pelo CI |
| `ingestion/batch/<marca>/<fonte>/README.md` | Como rodar local, variáveis próprias, objetos, decisões de incremental e idempotência | Sim |
| `docs/runbooks/<marca>/<fonte>.md` | O que fazer quando falhar, como reprocessar | Antes de prd |

Nada de valores reais nesses arquivos: só estruturas e exemplos inventados.

### 3.8 Validar na sua máquina

```bash
# na raiz: lint e o contrato de TODAS as ingestões
uv run ruff format .
uv run ruff check . --fix
uv run pytest
uv run pre-commit run --all-files   # as verificações do commit no repositório inteiro, como o CI

# na pasta: os seus testes, com as dependências da ingestão
cd ingestion/batch/<marca>/<fonte>
pip install -r requirements.txt pytest
python -m pytest tests

# opcional, com Docker instalado: o mesmo build do CI
docker build --build-arg VERSAO=local -t conector-<fonte>:local .
```

Se o contrato falhar, a mensagem diz exatamente o que ajustar (ex.: `crie schemas/clientes.json`, `'fonte: x' deve ser igual ao nome da pasta`).

### 3.9 Abrir o PR

```bash
git add ingestion/batch/<marca>/<fonte> docs/fontes/<marca>/<fonte>.md governance/contratos/<marca>/<dominio>/<fonte>
git commit -m "feat(<fonte>): adiciona ingestão <fonte>"
git push -u origin feat/ingestao-<fonte>
```

Preencha o checklist do PR. O GitHub roda:

| Workflow | O que faz | O que conferir |
|---|---|---|
| **CI** → Lint, testes e segredos | ruff, contrato de todas as ingestões, pre-commit (gitleaks, arquivos de dados, notebooks, arquivos grandes) | Verde |
| **CI** → Ingestão `<fonte>` | Seus testes e o `docker build`, **só da sua pasta** | Verde |
| **Terraform** → plan (hml, e prd quando ligado) | Comentado no PR | **Só criações** da sua fonte: 1 dataset, N tabelas, N secrets, 1 Job e as permissões. **Nenhum** `update` ou `destroy` em outra coisa |

**Na revisão, o revisor confere:** idempotência, landing antes da bronze, colunas técnicas, nenhum segredo ou dado real, e o `plan`. Com aprovação e CI verde, faça o merge.

---

## 4. Depois do merge

> Os comandos `gcloud` abaixo usam a conta dona dos projetos. Se você tem mais de uma configuração do gcloud, prefixe cada comando com `CLOUDSDK_ACTIVE_CONFIG_NAME=<config>` em vez de trocar a ativa.

### 4.1 hml (automático)

O workflow **CD ingestões** roda sozinho e:

1. detecta que a sua ingestão mudou;
2. constrói e publica `conector-<fonte>:<commit>` no repositório de imagens da marca, `ingestao-<marca>`;
3. roda o `terraform apply` em `esteira-cicd-hml` (cria dataset, tabelas, secrets vazios e o Job);
4. aponta o Job para a imagem nova.

Confira em Actions → CD ingestões: o resumo lista o Job e a imagem.

### 4.2 Cadastrar o valor dos secrets

Pela pessoa responsável pelo acesso à fonte, uma vez por ambiente:

```bash
gcloud secrets versions add lab-<fonte>-<sufixo> --project=esteira-cicd-hml --data-file=-
# digite o valor, Enter, Ctrl+D (Ctrl+Z e Enter no Windows)
```

Ou no console: Secret Manager → secret → *New version*. Nunca em código, PR, chat ou e-mail.

### 4.3 Testar em hml

```bash
gcloud run jobs execute conector-<fonte>-<marca> --project=esteira-cicd-hml --region=us-central1 --wait
```

1. A execução termina com sucesso (Cloud Run → Jobs → Executions; logs no Cloud Logging).
2. Os arquivos aparecem em `gs://esteira-cicd-hml-<marca>-landing/<fonte>/<objeto>/dt_carga=<data>/`.
3. **Rode de novo o mesmo período** e confira que a contagem de linhas da bronze não dobrou.

Para ajustar código ou configuração, é um novo PR na mesma pasta. Só a sua ingestão é reconstruída.

### 4.4 Agendar

Este laboratório ainda não tem orquestrador: a execução é manual (4.3). Quando houver um (ex.: Cloud Composer ou Cloud Scheduler), ele só manda o Job rodar (`CloudRunExecuteJobOperator` no Airflow) e acompanha o resultado. A identidade dele entra na variável `executores` do módulo `ingestao`, que concede `roles/run.jobsExecutorWithOverrides` no Job.

---

## 5. Levar para prd

Uma ingestão só existe em prd se o `ingestao.yaml` dela disser `ambientes: [hml, prd]`. Com `[hml]`, o `envs/prd` e o deploy de prd a ignoram, mesmo ela estando na `main`. Assim uma ingestão ainda em teste não vai para prd junto com as prontas.

O deploy de prd usa **as mesmas imagens** já testadas em hml: não há build em prd. O CD copia a imagem do `ingestao-<marca>` de hml para o `ingestao-<marca>` de prd e confere que é idêntica (mesmo digest) antes de apontar o Job para ela.

1. Com a ingestão validada em hml (seção 4.3) e o runbook escrito, abra um **PR pequeno** que só troca `ambientes: [hml]` por `ambientes: [hml, prd]`. No PR, o plan de prd (comentado pelo Terraform) mostra o que será criado em prd: confira que são só os recursos da sua fonte.
2. Depois do merge, a plataforma roda o deploy de prd: Actions → **CD ingestões** → *Run workflow* com `implantar_prd` marcado. Só quem está na variável `PRD_APROVADORES` consegue; para os demais, o job `Autorizar prd` falha.
3. A pessoa responsável cadastra os secrets em `esteira-cicd-prd` (como em 4.2).
4. Teste a execução em prd como em 4.3, trocando o projeto para `esteira-cicd-prd`.

> **Tirar uma ingestão de prd** (voltar para `[hml]`) **não** é feito pela esteira: o deploy de prd para antes do apply se o plano for destruir ou recriar qualquer recurso, e o dataset, as tabelas e os secrets têm proteção contra exclusão. Fale com a plataforma: a remoção em prd é manual, com confirmação e backup.

---

## 6. Desenvolver e testar em hml: o que fazer e o que evitar

**Não crie à mão** (console, `bq mk`, `gcloud ... create`) o dataset `<marca>_bronze_<fonte>`, as tabelas, os secrets `<marca>-<fonte>-*` ou o Job `conector-<fonte>-<marca>`. Esses nomes são da esteira: se o recurso já existir quando o PR for mergeado, o `terraform apply` falha com *Already exists* e o deploy de hml para **para todas as ingestões** até alguém resolver. O bucket landing não precisa ser criado: ele já existe por marca.

O caminho recomendado para ter onde testar cedo:

| Fase | O que fazer | Onde grava |
|---|---|---|
| 1. Explorar a fonte | Notebook em `exploracao/<fonte>/`, sem gravar no GCP | Na sua máquina (apague os dados locais depois) |
| 2. Escrever o código | Testes com dados inventados | — |
| 3. **PR de esqueleto** | Pasta com código que já roda, `tabelas: []` (ou só as de schema estável) e `segredos:` | O merge cria em hml o dataset, os secrets e o Job |
| 4. Testar em hml | Cadastrar os secrets e executar o Job (4.3) | Landing e dataset reais de hml |
| 5. PRs seguintes | Acrescentar tabelas e ajustar código, um PR por vez | — |

Assim o Job e o dataset existem em hml desde o primeiro PR, mesmo com `tabelas: []` enquanto a API ainda está sendo mapeada.

**Já criou algo à mão em hml?** Avise o time de plataforma **antes** do merge. Ou o recurso é apagado (se só tem dado de teste) ou é importado no Terraform num PR da plataforma.

---

## 7. Alterações depois que a ingestão existe

| Quero | Edite | Efeito | Cuidado |
|---|---|---|---|
| Mudar a extração | Código | Nova imagem, só da sua ingestão | — |
| Mais memória, CPU, timeout | `recursos:` | Job atualizado, sem imagem nova | — |
| Nova configuração | `variaveis:` | Job atualizado | Mesmo valor em hml e prd |
| Tabela nova | `tabelas:` + `schemas/<tabela>.json` | Tabela criada | — |
| Coluna nova | `schemas/<tabela>.json` | Coluna acrescentada | Só `NULLABLE` |
| Mudar tipo, remover ou renomear coluna | — | **Bloqueado** (exige recriar a tabela) | PR da plataforma |
| Remover tabela | — | **Bloqueado** (`prevent_destroy`) | Decisão explícita, PR da plataforma |
| Secret novo | `segredos:` | Secret vazio criado | Cadastrar o valor nos dois ambientes |
| Remover secret | — | **Bloqueado** (`prevent_destroy`): apagar o secret apaga todas as versões | Decisão explícita, PR da plataforma |
| Levar para prd | `ambientes: [hml, prd]` | Recursos criados em prd no próximo deploy de prd | Seção 5 |
| Tirar de prd | — | **Bloqueado** no deploy de prd | Decisão explícita, com a plataforma |
| Renomear a fonte ou trocar a marca | — | Recriaria tudo: bloqueado | Fale com a plataforma |
| Remover a ingestão | — | Dataset e tabelas protegidos | Decisão explícita, PR da plataforma |

---

## 8. Problemas comuns

| Sintoma | Causa | O que fazer |
|---|---|---|
| `test_manifesto_valido` falha | Campo faltando, desconhecido ou fora do padrão | Leia a mensagem: ela diz o campo e a regra |
| `crie schemas/<tabela>.json` | Tabela em `tabelas:` sem schema | Crie o arquivo com o mesmo nome |
| `'<coluna>' é reservado às colunas técnicas` | Coluna com `_` no início, `cod_empresa` ou `payload` | Renomeie; as técnicas são da plataforma |
| `crie docs/fontes/<marca>/<fonte>.md` ou `crie governance/contratos/<marca>/...` | Documentação faltando | Seção 3.7 |
| `mantenha 'ARG VERSAO'...` | Dockerfile sem a versão embutida | Volte as duas linhas do template |
| `docker build` falha só no CI | Dependência sem versão, ou arquivo fora da pasta | Versões fixas; tudo dentro de `ingestion/batch/<marca>/<fonte>/` |
| `plan`: "a marca ... não está cadastrada neste ambiente" | Marca sem SA e landing no ambiente | Seção 2.2: peça à plataforma |
| `plan` mostra `destroy` ou `must be replaced` | Mudança incompatível (schema, nome, secret removido) | Não faça merge; seção 7 |
| Deploy: `Already exists` | Recurso criado à mão com o nome da esteira | Seção 6 |
| Execução: `NotFound` em `.../versions/latest` | Secret ainda sem valor | Cadastre a versão (4.2) |
| Execução: `OOMKilled` ou timeout | Recursos insuficientes | Ajuste `recursos:` |
| Segunda execução dobrou as linhas | Carga não idempotente | Revise a `chave` do `mesclar()` |

---

## 9. Primeira ingestão de uma marca: cadastrar a marca

**Quem faz:** quem cuida da pasta `infra/terraform/`. **Quando:** uma vez por marca, antes da primeira ingestão dela. Abaixo, o exemplo com a marca `outra`.

### 9.1 O que é "cadastrar a marca"

Cada marca tem, em cada projeto (hml e prd), quatro coisas que todas as ingestões dela usam:

| O quê | Nome | Para quê |
|---|---|---|
| Service account | `sa-outra-ingest` | A identidade com que os Jobs da marca rodam. Ela só enxerga os dados da `outra` |
| Bucket landing | `esteira-cicd-hml-outra-landing` (em prd, `esteira-cicd-prd-outra-landing`) | Onde as ingestões da marca guardam o dado bruto |
| Repositório de imagens | `ingestao-outra` | Onde o CD guarda as imagens das ingestões da marca |
| Permissões | — | A SA pode gravar no bucket; o CD pode criar Jobs que rodam com a SA; a SA vê só as linhas da `outra` na `ops_ingestao.controle_cargas` |

Ninguém cria isso à mão. Existe uma "receita" pronta no Terraform que cria tudo isso de uma vez, em `infra/terraform/modules/marca/`. Cadastrar a marca é **usar essa receita** com o nome da marca nova, escrevendo alguns trechos em 2 arquivos de cada ambiente. A receita em si não é alterada.

> Em Terraform, a receita se chama **módulo**, e o trecho que usa a receita se chama **bloco `module`**. Quando a mensagem de erro do `plan` diz que a marca "não está cadastrada neste ambiente", é porque falta esse bloco `module "marca_<marca>"` (e as linhas do passo 9.2).

### 9.2 Arquivos a editar

São 2 arquivos (`main.tf` e `ingestoes.tf`) em `infra/terraform/envs/hml/` e os **mesmos 2** em `infra/terraform/envs/prd/`. Em cada um, você copia o que já existe para a `lab` e troca o nome.

**Mudança 1: `main.tf`, seção "Marcas".** Já existe o trecho da lab (em hml ele tem também a linha `leitores_imagens`, explicada logo abaixo):

```hcl
module "marca_lab" {
  source = "../../modules/marca"

  projeto  = local.projeto
  ambiente = local.ambiente
  marca    = "lab"
  regiao   = local.regiao
  dono     = local.dono

  implantadores = [local.sa_cicd_apply_member]
}
```

Logo abaixo dele, acrescente uma cópia, trocando só as duas linhas marcadas:

```hcl
module "marca_outra" {                       # <- troque lab por outra
  source = "../../modules/marca"

  projeto  = local.projeto
  ambiente = local.ambiente
  marca    = "outra"                         # <- troque lab por outra
  regiao   = local.regiao
  dono     = local.dono

  implantadores = [local.sa_cicd_apply_member]
}
```

É esse trecho que cria a SA, o bucket, o repositório de imagens e as permissões. O resto (projeto, ambiente, região) vem do próprio arquivo e já é diferente em hml e em prd.

**Só em `envs/hml/main.tf`:** acrescente também a linha `leitores_imagens`, igual à do bloco da lab. Ela deixa o CD de prd ler as imagens da marca em hml para copiá-las para prd. Sem ela, o deploy de prd da marca falha na cópia da imagem.

```hcl
module "marca_outra" {
  ...
  implantadores = [local.sa_cicd_apply_member]

  leitores_imagens = ["serviceAccount:sa-cicd-apply@esteira-cicd-prd.iam.gserviceaccount.com"]   # <- só em hml
}
```

Em `envs/prd/main.tf` o bloco fica sem essa linha.

**Mudança 2: `main.tf`, seção "Plataforma", dentro do `module "plataforma"`.** Procure a lista `marcas` e acrescente uma linha para a `outra`:

```hcl
  marcas = {
    lab = { sa_ingest_member = module.marca_lab.sa_ingest_member }
    outra    = { sa_ingest_member = module.marca_outra.sa_ingest_member }    # <- nova linha
  }
```

Isso dá à `sa-outra-ingest` acesso à `ops_ingestao.controle_cargas`, vendo só as linhas da `outra`.

**Mudança 3: `ingestoes.tf`.** Este arquivo liga cada `ingestao.yaml` à marca dele. Acrescente a marca em dois lugares:

```hcl
  marcas_ingestao = {
    lab = module.marca_lab
    outra    = module.marca_outra              # <- nova linha
  }
```

e, no fim do arquivo:

```hcl
  depends_on = [module.marca_lab, module.marca_outra]    # <- acrescente module.marca_outra
```

A primeira mudança é a que faz o `marca: outra` do `ingestao.yaml` funcionar. A segunda garante que a SA e o bucket da marca sejam criados antes dos Jobs dela.

Não é preciso mexer em `outputs.tf`: o output `marcas` já mostra a SA, o bucket e o repositório de toda marca listada em `marcas_ingestao`.

### 9.3 Conferir, abrir o PR e aplicar

1. Branch `infra/marca-outra`. Na raiz, rode `terraform fmt -recursive infra/terraform`, que acerta o alinhamento.
2. Abra o PR. O `terraform plan` comentado no PR deve mostrar **só criações** da `outra` em cada ambiente: a `sa-outra-ingest`, o bucket `esteira-cicd-<ambiente>-outra-landing`, o repositório `ingestao-outra`, as permissões do bucket e da SA, a política de linhas `rap_outra_ingest` e o acesso ao `ops_ingestao`. **Nenhuma** alteração ou remoção em recursos da lab.
3. Depois do merge, o CD aplica em hml sozinho. prd é aplicado no próximo deploy de prd (seção 5).
4. Conceda, em cada projeto, o papel de projeto `roles/bigquery.jobUser` para a `sa-outra-ingest`: `bash infra/scripts/bootstrap/papeis_projeto_marca.sh hml outra --apply` (e `prd` depois do primeiro deploy de prd). Esse papel é do projeto e fica fora do Terraform. Sem ele, o Job da marca não consegue rodar consultas no BigQuery.

Só depois disso a primeira ingestão da `outra` pode abrir o PR dela.

> **A marca já tem SA ou bucket criados à mão?** Não siga este passo a passo como está: o `apply` falharia com *Already exists*. Os recursos existentes precisam ser **importados** para o Terraform no mesmo PR, com as configurações que já têm, para nada mudar. Use blocos `import` em `infra/terraform/envs/<ambiente>/main.tf`, com o endereço do recurso no módulo (ex.: `module.marca_outra.google_storage_bucket.landing`). O critério é o `plan` não mostrar nenhuma alteração ou remoção nos recursos que já existiam.

---

## 10. Referências

- [README do template](../ingestion/batch/_template/README.md): o contrato, de forma resumida
- [Do código à execução](infraestrutura-e-cicd.md): a esteira por dentro: workflows, identidades, prd e problemas comuns
