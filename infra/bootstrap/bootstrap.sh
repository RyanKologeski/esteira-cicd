#!/usr/bin/env bash
# Bootstrap único por projeto GCP (rodado da máquina local, não pela esteira).
# Cria o que a esteira precisa para existir:
#   - APIs habilitadas
#   - bucket do state do Terraform
#   - repositório do Artifact Registry (compartilhado: build uma vez, deploy em N ambientes)
#   - Workload Identity Federation (GitHub Actions -> GCP sem chave JSON)
#   - service account de deploy usada pela esteira
#
# Uso: PROJECT_ID=esteira-cicd-hml GITHUB_REPO=RyanKologeski/esteira-cicd ./bootstrap.sh
# Idempotente: pode rodar de novo sem quebrar.
set -euo pipefail

: "${PROJECT_ID:?defina PROJECT_ID}"
: "${GITHUB_REPO:?defina GITHUB_REPO (owner/repo)}"
REGION="${REGION:-us-central1}"
AR_REPO="${AR_REPO:-esteira}"
# Projeto onde mora o Artifact Registry. Se for outro projeto (ex.: prd usando a
# imagem publicada em hml), o AR não é criado aqui: só damos leitura cruzada.
AR_PROJECT_ID="${AR_PROJECT_ID:-$PROJECT_ID}"
# Condição da WIF. Padrão: qualquer workflow do repo. Para prd, restrinja ao
# GitHub Environment (que tem aprovação manual), ex.:
#   WIF_CONDITION="assertion.repository_id=='<id>' && assertion.environment=='prd'"
# Use claims separadas, não o 'sub' inteiro: repos novos usam subject imutável
# (repo:owner@<id>/repo@<id>:...). ID do repo: gh api repos/owner/repo --jq .id
WIF_CONDITION="${WIF_CONDITION:-assertion.repository=='${GITHUB_REPO}'}"
POOL_ID="github"
PROVIDER_ID="github"
SA_NAME="sa-cicd-deploy"
SA_EMAIL="${SA_NAME}@${PROJECT_ID}.iam.gserviceaccount.com"
TFSTATE_BUCKET="${PROJECT_ID}-tfstate"

gc() { gcloud --project="$PROJECT_ID" --quiet "$@"; }

PROJECT_NUMBER="$(gc projects describe "$PROJECT_ID" --format='value(projectNumber)')"
echo ">> Projeto ${PROJECT_ID} (${PROJECT_NUMBER}), região ${REGION}, repo ${GITHUB_REPO}"

echo ">> Habilitando APIs"
gc services enable \
  iam.googleapis.com iamcredentials.googleapis.com sts.googleapis.com \
  cloudresourcemanager.googleapis.com serviceusage.googleapis.com \
  artifactregistry.googleapis.com run.googleapis.com \
  bigquery.googleapis.com storage.googleapis.com

echo ">> Bucket do state do Terraform: gs://${TFSTATE_BUCKET}"
if ! gc storage buckets describe "gs://${TFSTATE_BUCKET}" >/dev/null 2>&1; then
  gc storage buckets create "gs://${TFSTATE_BUCKET}" --location="$REGION" \
    --uniform-bucket-level-access --public-access-prevention
  gc storage buckets update "gs://${TFSTATE_BUCKET}" --versioning
fi

if [ "$AR_PROJECT_ID" = "$PROJECT_ID" ]; then
  echo ">> Artifact Registry: ${AR_REPO}"
  if ! gc artifacts repositories describe "$AR_REPO" --location="$REGION" >/dev/null 2>&1; then
    gc artifacts repositories create "$AR_REPO" --repository-format=docker \
      --location="$REGION" --description="Imagens da esteira CI/CD"
  fi
fi

echo ">> Service account de deploy: ${SA_EMAIL}"
if ! gc iam service-accounts describe "$SA_EMAIL" >/dev/null 2>&1; then
  gc iam service-accounts create "$SA_NAME" --display-name="CI/CD deploy (GitHub Actions)"
fi

echo ">> Papéis da SA de deploy"
for role in \
  roles/storage.admin \
  roles/bigquery.admin \
  roles/run.admin \
  roles/artifactregistry.writer \
  roles/iam.serviceAccountAdmin \
  roles/iam.serviceAccountUser \
  roles/serviceusage.serviceUsageConsumer; do
  gc projects add-iam-policy-binding "$PROJECT_ID" \
    --member="serviceAccount:${SA_EMAIL}" --role="$role" --condition=None >/dev/null
  echo "   ok ${role}"
done

# Concessão DELEGADA: a SA de deploy pode alterar o IAM do projeto, mas a condição só
# permite conceder/remover os papéis listados (as SAs das ingestões precisam de jobUser
# no projeto). Sem isso, ou o Terraform não consegue, ou ganharia poder total de IAM.
echo ">> Concessão delegada (projectIamAdmin restrito a bigquery.jobUser)"
CONDICAO="$(mktemp)"
cat > "$CONDICAO" <<'YAML'
title: delegar-papeis-ingestao
description: Só pode conceder/remover os papéis de projeto usados pelas ingestões
expression: api.getAttribute('iam.googleapis.com/modifiedGrantsByRole', []).hasOnly(['roles/bigquery.jobUser'])
YAML
gc projects add-iam-policy-binding "$PROJECT_ID" \
  --member="serviceAccount:${SA_EMAIL}" --role=roles/resourcemanager.projectIamAdmin \
  --condition-from-file="$CONDICAO" >/dev/null
rm -f "$CONDICAO"
echo "   ok roles/resourcemanager.projectIamAdmin (condicional)"

echo ">> Workload Identity Pool/Provider"
if ! gc iam workload-identity-pools describe "$POOL_ID" --location=global >/dev/null 2>&1; then
  gc iam workload-identity-pools create "$POOL_ID" --location=global \
    --display-name="GitHub Actions"
fi
if ! gc iam workload-identity-pools providers describe "$PROVIDER_ID" \
    --location=global --workload-identity-pool="$POOL_ID" >/dev/null 2>&1; then
  gc iam workload-identity-pools providers create-oidc "$PROVIDER_ID" \
    --location=global --workload-identity-pool="$POOL_ID" \
    --display-name="GitHub Actions OIDC" \
    --issuer-uri="https://token.actions.githubusercontent.com" \
    --attribute-mapping="google.subject=assertion.sub,attribute.repository=assertion.repository,attribute.ref=assertion.ref" \
    --attribute-condition="$WIF_CONDITION"
else
  gc iam workload-identity-pools providers update-oidc "$PROVIDER_ID" \
    --location=global --workload-identity-pool="$POOL_ID" \
    --attribute-condition="$WIF_CONDITION" >/dev/null
fi
echo "   condição: ${WIF_CONDITION}"

if [ "$AR_PROJECT_ID" != "$PROJECT_ID" ]; then
  echo ">> Leitura cruzada no AR ${AR_PROJECT_ID}/${AR_REPO}"
  # Garante que o service agent do Cloud Run deste projeto exista.
  gcloud beta services identity create --service=run.googleapis.com \
    --project="$PROJECT_ID" --quiet >/dev/null 2>&1 || true
  for member in \
    "serviceAccount:service-${PROJECT_NUMBER}@serverless-robot-prod.iam.gserviceaccount.com" \
    "serviceAccount:${SA_EMAIL}"; do
    gcloud artifacts repositories add-iam-policy-binding "$AR_REPO" \
      --project="$AR_PROJECT_ID" --location="$REGION" \
      --member="$member" --role=roles/artifactregistry.reader --quiet >/dev/null
    echo "   ok reader -> ${member}"
  done
fi

echo ">> Permitindo que o repo ${GITHUB_REPO} assuma a SA de deploy"
gc iam service-accounts add-iam-policy-binding "$SA_EMAIL" \
  --role=roles/iam.workloadIdentityUser \
  --member="principalSet://iam.googleapis.com/projects/${PROJECT_NUMBER}/locations/global/workloadIdentityPools/${POOL_ID}/attribute.repository/${GITHUB_REPO}" \
  >/dev/null

WIF_PROVIDER="projects/${PROJECT_NUMBER}/locations/global/workloadIdentityPools/${POOL_ID}/providers/${PROVIDER_ID}"
cat <<EOF

=== Bootstrap concluído. Variáveis para o GitHub ===
GCP_PROJECT_ID = ${PROJECT_ID}
GCP_REGION     = ${REGION}
WIF_PROVIDER   = ${WIF_PROVIDER}
DEPLOY_SA      = ${SA_EMAIL}
TFSTATE_BUCKET = ${TFSTATE_BUCKET}
AR_REPO        = ${AR_REPO}
EOF
