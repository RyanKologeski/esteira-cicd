# Template de ingestão

Copie esta pasta para `ingestoes/<nome>/` e escreva o seu código **do jeito que quiser**:
API, banco, arquivo, um script só ou vários módulos. A plataforma não olha para dentro do código.
Ela só exige o **contrato** abaixo.

## Contrato

| # | Regra | Por quê |
|---|---|---|
| 1 | A pasta tem `ingestao.yaml`, `Dockerfile` e `schemas/<tabela>.json` para cada tabela | É o que a plataforma lê para criar a infra e a imagem |
| 2 | A imagem roda a extração e **termina**: código `0` = sucesso, diferente de `0` = falha | É o que o Cloud Run Job executa |
| 3 | Toda configuração vem de **variáveis de ambiente** | A mesma imagem roda em hml e prd |
| 4 | Grava **só** no dataset recebido em `DATASET` | A service account da ingestão só tem acesso a ele |
| 5 | **Idempotente por `DATA_REFERENCIA`**: rodar de novo a mesma data substitui, nunca duplica | Retry, reexecução manual e backfill acontecem |
| 6 | Preenche as colunas da plataforma: `_data_referencia`, `_execucao_id`, `_versao`, `_ingerido_em` | Rastreabilidade: qual código, qual execução, qual data |

O `carga_bigquery.py` deste template já cumpre as regras 5 e 6: `carregar_particao()` sobrescreve
a partição da data de referência (`WRITE_TRUNCATE` em `tabela$AAAAMMDD`) e preenche as colunas
da plataforma. Copie e use, ou faça o seu, desde que respeite o contrato.

## Variáveis que a plataforma injeta

| Variável | Quem define | Valor |
|---|---|---|
| `PROJECT_ID` | Terraform | Projeto do ambiente |
| `AMBIENTE` | Terraform | `hml` ou `prd` |
| `DATASET` | Terraform | `bronze_<nome>` |
| `VERSAO` | Build da imagem | SHA do commit |
| `DATA_REFERENCIA` | Quem executa (orquestrador, execução manual) | `AAAA-MM-DD`. Se ausente, a ingestão decide o padrão (ex.: hoje ou D-1) |
| `CLOUD_RUN_EXECUTION` | Cloud Run | ID da execução |
| as de `variaveis:` do manifesto | Terraform | Ex.: URL de uma API |

## Schemas

`schemas/<tabela>.json` lista **só as colunas do seu dado**, no formato de schema do BigQuery.
A plataforma acrescenta as colunas `_...` e particiona a tabela por `_data_referencia`.
Nomes começando com `_` são reservados.

## Rodar local

```bash
cd ingestoes/<nome>
pip install -r requirements.txt pytest
python -m pytest tests
DRY_RUN=true python main.py      # se a sua ingestão suportar
```
