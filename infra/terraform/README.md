# Terraform

Infraestrutura como código da esteira no GCP. O fluxo completo (CI/CD, identidades, o que fica fora do Terraform) está em [`docs/infraestrutura-e-cicd.md`](../../docs/infraestrutura-e-cicd.md).

```
terraform/
├── .tflint.hcl
├── modules/
│   ├── marca/        SA de ingestão, bucket landing e repositório de imagens ingestao-<marca> de uma marca,
│   │                 e quem pode implantar Jobs com a SA
│   ├── ingestao/     tudo de uma ingestão a partir do ingestao.yaml: dataset bronze, tabelas, secrets e Cloud Run Job
│   └── plataforma/   recursos compartilhados: ops_ingestao.controle_cargas (RLS por marca)
└── envs/
    ├── hml/          projeto esteira-cicd-hml (estado em gs://esteira-cicd-hml-tfstate, prefixo envs/hml);
    │                 ingestoes.tf descobre os ingestion/batch/<marca>/<fonte>/ingestao.yaml
    └── prd/          projeto esteira-cicd-prd (estado em gs://esteira-cicd-prd-tfstate, prefixo envs/prd);
                      mesmos módulos de hml; o CD copia para cá as imagens testadas em hml
```

O `terraform.yml` faz fmt, validate e tflint dos dois ambientes e o plan comentado no PR; o `apply` é feito pelo CD das ingestões (`cd-ingestao.yml` → `_deploy.yml`), depois do merge: hml primeiro; prd só à mão, por quem está na variável `PRD_APROVADORES`.

## Versões

| Item | Versão |
|---|---|
| Terraform | `~> 1.17` |
| Provider `hashicorp/google` | `~> 8.9` (versão exata e hashes em `envs/<ambiente>/.terraform.lock.hcl`) |
| tflint | ruleset `google` 0.41.0 |

## Como rodar localmente

Pré-requisito: credencial da conta dona dos projetos (ADC ou `GOOGLE_OAUTH_ACCESS_TOKEN`). Nenhuma chave JSON.

```bash
cd infra/terraform/envs/hml
terraform init
terraform fmt -recursive -check ../..
terraform validate
tflint --init --config="$(pwd)/../../.tflint.hcl"
tflint --config="$(pwd)/../../.tflint.hcl"
terraform plan -lock=false
```

O `apply` não é feito localmente: roda pelo pipeline após o merge.

## Como adicionar

- **Uma marca:** novo bloco `module "marca_<marca>"` em `envs/<ambiente>/main.tf` (em hml, com `leitores_imagens`), a entrada em `module.plataforma.marcas` e em `local.marcas_ingestao` e no `depends_on` (`ingestoes.tf`). Passo a passo no [guia](../../docs/guia-nova-ingestao.md), seção 9.
- **Uma fonte:** nada aqui. A pasta `ingestion/batch/<marca>/<fonte>/` com o `ingestao.yaml` basta.

## Regras

- Rótulos obrigatórios em todo recurso: `ambiente`, `marca`, `dominio`, `pipeline`, `dono`. Os módulos aplicam a convenção.
- Bucket landing, datasets, tabelas bronze, secrets e a tabela de controle têm `prevent_destroy`; os Cloud Run Jobs têm `deletion_protection`: remover um deles exige mudar o código de propósito.
- IAM no nível do projeto e APIs ficam fora deste código (scripts em `infra/scripts/bootstrap/`).
- Nenhum `*.tfstate`, `*.tfvars` ou plano salvo no repositório.
