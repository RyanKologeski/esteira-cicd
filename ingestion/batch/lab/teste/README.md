# Template de ingestão

Copie esta pasta para `ingestion/batch/<marca>/<fonte>/` (ex.: `ingestion/batch/lab/swapi/`) e escreva a extração **do jeito que quiser**: API, banco ou arquivo, um script só ou vários módulos. A plataforma não olha para dentro do código. Ela exige só o **contrato** abaixo.

> Passo a passo completo, do primeiro arquivo até prd: [Guia: como subir uma nova ingestão](../../../docs/guia-nova-ingestao.md).

## Checklist: terminei o código, e agora?

1. Copie `ingestion/batch/_template/` para `ingestion/batch/<marca>/<fonte>/` e coloque o seu código lá dentro. A pasta da marca é a da marca dona da ingestão (aqui, `lab`).
2. Preencha o `ingestao.yaml`: fonte (= nome da pasta da fonte), marca (= nome da pasta da marca), descrição, domínio, dono, tabelas, segredos e, se precisar, recursos e variáveis.
3. Crie `schemas/<tabela>.json` para cada tabela, com **só as colunas do seu dado**.
4. Ajuste o `Dockerfile` e o `requirements.txt` se precisar (driver de banco, pacotes do sistema).
5. Escreva `docs/fontes/<marca>/<fonte>.md` e o contrato em `governance/contratos/<marca>/<dominio>/<fonte>/`.
6. Abra **um PR**. Você não escreve Terraform e não mexe em workflow.

Depois do merge, a pessoa responsável cadastra o **valor** de cada secret no Secret Manager. O valor nunca passa pelo repositório.

## Contrato

| # | Regra | Por quê |
|---|---|---|
| 1 | A pasta tem `ingestao.yaml`, `Dockerfile`, `requirements.txt` e `schemas/<tabela>.json` para cada tabela | É o que a plataforma lê para criar a infraestrutura e a imagem |
| 2 | A imagem roda a extração e **termina**: código `0` é sucesso, outro código é falha | É o que o Cloud Run Job executa e o que o orquestrador acompanha |
| 3 | Toda configuração vem de **variáveis de ambiente** | A mesma imagem roda em hml e em prd |
| 4 | O dado bruto vai **primeiro para a landing** da marca e depois para a bronze. Grava **só** no `BUCKET_LANDING` e no `DATASET_BRONZE` recebidos | Reprocessar sem consultar a origem de novo; a SA da marca limita o acesso |
| 5 | **Idempotente**: rodar de novo o mesmo período substitui, nunca duplica | Retry, reexecução manual e backfill acontecem |
| 6 | Preenche as colunas técnicas da bronze: `_ingested_at`, `_source`, `_ingestion_mode`, `_batch_id`, `_op` (quando a origem informa) e `cod_empresa` | Liga cada linha à carga e à marca |

A lógica incremental (o que buscar em cada execução) fica no seu código.

## Arquivos de exemplo

| Arquivo | O que faz | Use se quiser |
|---|---|---|
| `main.py` | Esqueleto: extrai, grava na landing, carrega a bronze | Troque pelo seu fluxo |
| `plataforma.py` | Lê as variáveis do Job, gera o `batch_id`, monta os rótulos de custo, lê secrets e grava na landing | Copie como está |
| `carga_bigquery.py` | `colunas_tecnicas()` e `mesclar()`: `MERGE` pela chave, idempotente | Copie como está |

Código de outra ingestão (retry HTTP, log JSON...) pode ser **copiado** para a sua pasta. Nada é instalado de fora: cada imagem depende só da própria pasta.

## `ingestao.yaml`

| Campo | Obrigatório | Valor |
|---|---|---|
| `fonte` | Sim | Nome da pasta da fonte, em snake_case |
| `marca` | Sim | Nome da pasta da marca. A marca precisa estar cadastrada na infraestrutura |
| `descricao` | Sim | O que a ingestão traz e de onde |
| `dominio` | Sim | Área de negócio dona do dado, em snake_case (ex.: `comercial`, `financeiro`, `pessoas`, `qualidade`, `clientes`, `pesquisas`) |
| `dono` | Sim | Rótulo de custo (`[a-z0-9_-]`) |
| `ambientes` | Sim | `[hml]` enquanto testa; `[hml, prd]` quando estiver pronta |
| `tabelas` | Sim | Lista de `{nome, descricao}`. Pode ser vazia enquanto a fonte está em mapeamento |
| `nome_exibicao` | Não | Nome da fonte nas descrições (padrão: `fonte`) |
| `segredos` | Não | Sufixos dos secrets: `api-token` vira `<marca>-<fonte>-api-token` |
| `recursos` | Não | `cpu`, `memoria`, `timeout`, `tentativas`, `tasks`, `paralelismo` |
| `variaveis` | Não | Configuração **não secreta** (ex.: URL da API) |
| `rede` | Não | `privada` se a fonte só responde na rede interna (exige a sub-rede do ambiente em `envs/<amb>/main.tf`) |

## Variáveis que o Job recebe

| Variável | Quem define | Valor |
|---|---|---|
| `PROJETO`, `AMBIENTE` | Terraform | `esteira-cicd-hml` e `hml` (ou prd) |
| `MARCA`, `FONTE`, `DOMINIO`, `DONO` | Terraform, do manifesto | Usadas nos rótulos e nas colunas técnicas |
| `DATASET_BRONZE` | Terraform | `<marca>_bronze_<fonte>` |
| `BUCKET_LANDING` | Terraform | `esteira-cicd-<ambiente>-<marca>-landing` |
| `SECRET_<SUFIXO>` | Terraform | **Nome** do secret (ex.: `SECRET_API_TOKEN=lab-exemplo-api-token`); o valor é lido no Secret Manager |
| `VERSAO` | Build da imagem | SHA do commit |
| `CLOUD_RUN_EXECUTION`, `CLOUD_RUN_TASK_INDEX`, `CLOUD_RUN_TASK_COUNT` | Cloud Run | Execução e task atual |
| as de `variaveis:` | Terraform, do manifesto | Ex.: `URL_FONTE` |

O orquestrador pode trocar variáveis numa execução (ex.: uma data ou um objeto). Os nomes acima são reservados: não use em `variaveis:`.

## Schemas

`schemas/<tabela>.json` lista só as colunas do seu dado, no formato de schema do BigQuery (`name`, `type`, `mode`, `description`). A plataforma acrescenta as colunas técnicas e particiona a tabela por dia de `_ingested_at`. Nomes começando com `_` e `cod_empresa` são reservados.

## Rodar local

```bash
cd ingestion/batch/<marca>/<fonte>
pip install -r requirements.txt pytest
python -m pytest tests
```

Nunca use dados reais em testes: só registros inventados.
