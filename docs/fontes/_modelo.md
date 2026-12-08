# Fonte: <Nome da fonte>

Modelo do mapeamento de uma fonte. Copie para `docs/fontes/<marca>/<fonte>.md` (o CI confere que o arquivo existe) e preencha. Nada de valores reais: só estruturas e exemplos inventados.

| Item | Valor |
|---|---|
| Marca | `<marca>` |
| Pasta da ingestão | `ingestion/batch/<marca>/<fonte>/` |
| Domínio | `<dominio>` |
| Dono técnico | |
| Dono de negócio | |

## 1. Acesso

- Tipo: API REST, banco (qual), arquivo (onde)
- Endereço base (sem credenciais)
- Autenticação: como é, quem fornece, onde fica (`segredos:` do manifesto)
- Rede: internet ou só rede interna (`rede: privada`)

## 2. Limites e comportamento

- Limite de requisições, timeout, janela de manutenção
- Erros conhecidos e como a fonte os sinaliza

## 3. Paginação

- Como pagina (página, cursor, offset) e o tamanho máximo

## 4. Objetos

| Objeto | Tabela bronze | Chave | Campo de alteração | Exclusões | Volume aproximado |
|---|---|---|---|---|---|
| | | | | | |

## 5. Dados pessoais e sensíveis

Campos com dado pessoal ou sensível, com a classificação que vai no contrato (`governance/contratos/<marca>/<dominio>/<fonte>/<objeto>.yaml`).

## 6. Carga

- Completa ou incremental (por qual campo)
- Chave do `MERGE` e por quê (histórico de versões ou foto atual)
- Formato na landing (JSON Lines para API, Parquet para banco)
- Frequência esperada

## 7. Pendências e dúvidas
