#!/usr/bin/env bash
# Deploy (cria ou atualiza) um Cloud Run Job e executa uma vez, esperando terminar.
#
# Uso: deploy_job.sh <nome-do-job> <imagem> <service-account> <env-vars>
#   env-vars no formato do gcloud: CHAVE=valor,CHAVE2=valor2
# Requer PROJECT_ID e REGION no ambiente. TASK_TIMEOUT opcional (padrão 300s).
set -euo pipefail

JOB="$1"
IMAGEM="$2"
SA="$3"
ENV_VARS="$4"
: "${PROJECT_ID:?}" "${REGION:?}"

echo "::group::Deploy ${JOB}"
gcloud run jobs deploy "$JOB" \
  --project="$PROJECT_ID" --region="$REGION" \
  --image="$IMAGEM" \
  --service-account="$SA" \
  --set-env-vars="$ENV_VARS" \
  --tasks=1 --max-retries=0 --task-timeout="${TASK_TIMEOUT:-300s}" \
  --labels="gerenciado=github-actions" \
  --quiet
echo "::endgroup::"

echo "::group::Execução ${JOB}"
gcloud run jobs execute "$JOB" --project="$PROJECT_ID" --region="$REGION" --wait
echo "::endgroup::"
