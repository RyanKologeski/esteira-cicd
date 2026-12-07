## O que muda

<!-- Resumo em 1 a 3 frases. -->

## Por quê

<!-- Issue, necessidade de negócio ou decisão (ADR) relacionada. -->

## Como testar

<!-- Comandos e o resultado esperado. Ex.: cd ingestion/batch/lab/swapi && python -m pytest tests -->

## Checklist

- [ ] Nenhum dado real, exportação, token ou senha no PR (fixtures só com dados inventados)
- [ ] `uv run ruff check .`, `uv run ruff format .` e `uv run pytest` passam localmente
- [ ] Testes novos ou atualizados para o que mudou
- [ ] Contrato de dados criado ou atualizado, se um objeto ou campo mudou
- [ ] Campos com dado pessoal ou sensível classificados no contrato
- [ ] Documentação atualizada (`docs/fontes/`, README do conector, runbook)
- [ ] Recursos e jobs novos com os rótulos `ambiente`, `marca`, `dominio`, `pipeline` e `dono`

## Precisa de recurso novo no GCP?

<!-- Secret, bucket, dataset, permissão... Descreva aqui. A criação é feita à parte, com aprovação. -->
