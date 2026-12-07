# Infraestrutura

Tudo o que cria ou configura recursos no GCP (projetos `esteira-cicd-hml` e `esteira-cicd-prd`).

| Pasta | Conteúdo |
|---|---|
| `config/` | Parâmetros sem segredos (ex.: ciclo de vida do bucket do estado) |
| `scripts/` | `detectar_ingestoes.py` (matriz do CI/CD) e `bootstrap/` (o que fica fora do Terraform) |
| `terraform/` | Infraestrutura como código: `modules/` reutilizáveis e `envs/hml`, `envs/prd` |

Regras:

- Nenhum recurso é criado ou alterado sem PR e `plan` revisado.
- Todo recurso recebe os rótulos `ambiente`, `marca`, `dominio`, `pipeline` e `dono`.
- Nenhum segredo, chave ou arquivo `*.tfstate` neste repositório.

Quem escreve ingestões normalmente não mexe aqui. Detalhes em [`docs/infraestrutura-e-cicd.md`](../docs/infraestrutura-e-cicd.md).
