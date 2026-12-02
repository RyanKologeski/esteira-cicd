#!/usr/bin/env bash
# Smoke test: conta linhas gravadas por ESTA versão (SHA) numa tabela e falha se for zero.
#
# Uso: smoke_bq.sh <dataset.tabela> <coluna-de-versao>
# Requer PROJECT_ID e GITHUB_SHA no ambiente.
set -euo pipefail

TABELA="$1"
COLUNA="$2"
: "${PROJECT_ID:?}" "${GITHUB_SHA:?}"

total=$(bq --project_id="$PROJECT_ID" query --use_legacy_sql=false --format=csv --quiet \
  "SELECT COUNT(*) FROM \`${PROJECT_ID}.${TABELA}\` WHERE ${COLUNA} = '${GITHUB_SHA}'" \
  | tail -n 1)

echo "${TABELA}: ${total} linhas da versão ${GITHUB_SHA}"
echo "- \`${TABELA}\`: ${total} linhas desta versão" >> "${GITHUB_STEP_SUMMARY:-/dev/null}"
[ "${total}" -ge 1 ]
