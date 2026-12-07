# Governança

| Pasta | Conteúdo |
|---|---|
| `contratos/` | Contratos de dados por marca, domínio e fonte: `contratos/<marca>/<dominio>/<fonte>/<objeto>.yaml`. Modelo em [`contratos/_modelo.yaml`](contratos/_modelo.yaml) |
| `classificacao/` | Taxonomia LGPD (policy tags "pessoal" e "sensível") e mapeamento de colunas |
| `glossario/` | Termos de negócio e definição dos indicadores |

Todo objeto ingerido tem contrato. Toda coluna com dado pessoal ou sensível é classificada no contrato e protegida por policy tag no BigQuery.
