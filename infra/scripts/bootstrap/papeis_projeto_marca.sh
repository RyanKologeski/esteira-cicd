#!/usr/bin/env bash
# Papéis de PROJETO da SA de ingestão de uma marca (sa-<marca>-ingest).
#
# O Terraform só concede permissões em recursos (bucket, dataset, secret, Job).
# Papel no nível do projeto fica fora dele, de propósito: quem roda este script
# é quem administra a IAM do projeto. Rode uma vez por marca e por ambiente,
# DEPOIS do primeiro apply que criou a SA da marca.
#
# Uso:
#   bash infra/scripts/bootstrap/papeis_projeto_marca.sh <hml|prd> <marca> [--apply]
#
# Com mais de uma configuração do gcloud:
#   CLOUDSDK_ACTIVE_CONFIG_NAME=<config> bash infra/scripts/bootstrap/papeis_projeto_marca.sh hml lab --apply

set -euo pipefail

AMBIENTE="${1:-}"
MARCA="${2:-}"
if [[ ! "${AMBIENTE}" =~ ^(hml|prd)$ || ! "${MARCA}" =~ ^[a-z][a-z0-9]{1,15}$ ]]; then
  echo "Uso: $0 <hml|prd> <marca> [--apply]" >&2
  exit 2
fi
PROJETO="esteira-cicd-${AMBIENTE}"
SA="sa-${MARCA}-ingest@${PROJETO}.iam.gserviceaccount.com"

# bigquery.jobUser: rodar consultas e cargas (load, MERGE) no projeto.
PAPEIS=(roles/bigquery.jobUser)

APLICAR=false
[[ "${3:-}" == "--apply" ]] && APLICAR=true

echo "Projeto: ${PROJETO} | SA: ${SA} | modo: $($APLICAR && echo EXECUÇÃO || echo SIMULAÇÃO)"
gcloud iam service-accounts describe "${SA}" --project="${PROJETO}" --format='value(email)' >/dev/null || {
  echo "A SA ${SA} não existe: cadastre a marca no Terraform e espere o apply." >&2
  exit 1
}
for papel in "${PAPEIS[@]}"; do
  printf '+ gcloud projects add-iam-policy-binding %s --member=serviceAccount:%s --role=%s\n' \
    "${PROJETO}" "${SA}" "${papel}"
  if $APLICAR; then
    gcloud projects add-iam-policy-binding "${PROJETO}" \
      --member="serviceAccount:${SA}" --role="${papel}" --condition=None --quiet >/dev/null
  fi
done
