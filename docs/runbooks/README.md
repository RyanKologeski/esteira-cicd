# Runbooks

Um runbook por ingestão em produção, na pasta da marca, como as ingestões (`ingestion/batch/<marca>/<fonte>/`): `<marca>/<fonte>.md`, com:

- o que a ingestão faz, quando roda e quem é o dono;
- como executar (`gcloud run jobs execute conector-<fonte>-<marca> ...`) e com quais variáveis;
- como saber se rodou bem (logs, landing, `ops_ingestao.controle_cargas`, contagem na bronze);
- como reprocessar uma data ou um `batch_id`;
- o que fazer em cada tipo de falha (credencial expirada, limite de requisições, mudança de schema);
- quem acionar.

Quando escrever: antes de trocar `ambientes: [hml]` por `ambientes: [hml, prd]`.

| Marca | Runbooks |
|---|---|
| lab | (nenhum ainda) |
