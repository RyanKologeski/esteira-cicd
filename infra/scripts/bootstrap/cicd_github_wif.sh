#!/usr/bin/env bash
# Bootstrap do CI/CD: autenticação do GitHub Actions no GCP por Workload
# Identity Federation (sem chave) e as service accounts do pipeline Terraform.
#
# Fica fora do Terraform de propósito: é o que permite o Terraform rodar no CI.
# Executado por quem administra a IAM do projeto (aqui, o dono dos projetos).
#
# Uso (um projeto por vez; cada ambiente tem o próprio pool e as próprias SAs):
#   bash infra/scripts/bootstrap/cicd_github_wif.sh hml            # só mostra os comandos (simulação)
#   bash infra/scripts/bootstrap/cicd_github_wif.sh hml --apply    # executa
#   bash infra/scripts/bootstrap/cicd_github_wif.sh prd [--apply]
#
# Com mais de uma configuração do gcloud, escolha a da conta dona dos projetos
# só para o comando, sem trocar a ativa:
#   CLOUDSDK_ACTIVE_CONFIG_NAME=<config> bash infra/scripts/bootstrap/cicd_github_wif.sh hml --apply
#
# Reexecutável: cada etapa verifica se o recurso já existe.

set -euo pipefail

AMBIENTE="${1:-}"
case "${AMBIENTE}" in
  hml) NUMERO_PROJETO="458769230253" ;;
  prd) NUMERO_PROJETO="945162401443" ;;
  *)
    echo "Uso: $0 <hml|prd> [--apply]" >&2
    exit 2
    ;;
esac
PROJETO="esteira-cicd-${AMBIENTE}"
REGIAO="us-central1"
BUCKET_ESTADO="esteira-cicd-${AMBIENTE}-tfstate"
REPOSITORIO="RyanKologeski/esteira-cicd"
# Prefixo do subject OIDC imutável que o GitHub emite para este repositório
# (gh api repos/RyanKologeski/esteira-cicd/actions/oidc/customization/sub).
# O formato antigo (repo:<owner>/<repo>:...) não casa com o token.
SUB_REPOSITORIO="repo:RyanKologeski@88587977/esteira-cicd@1480016344"

POOL="github"
PROVIDER="esteira-cicd"
SA_PLAN="sa-cicd-plan"
SA_APPLY="sa-cicd-apply"

SA_PLAN_EMAIL="${SA_PLAN}@${PROJETO}.iam.gserviceaccount.com"
SA_APPLY_EMAIL="${SA_APPLY}@${PROJETO}.iam.gserviceaccount.com"
POOL_ID="projects/${NUMERO_PROJETO}/locations/global/workloadIdentityPools/${POOL}"

# APIs que a esteira usa (federação, Terraform e execução das ingestões).
APIS=(
  iam.googleapis.com
  iamcredentials.googleapis.com
  sts.googleapis.com
  serviceusage.googleapis.com
  cloudresourcemanager.googleapis.com
  storage.googleapis.com
  bigquery.googleapis.com
  bigquerystorage.googleapis.com
  secretmanager.googleapis.com
  artifactregistry.googleapis.com
  run.googleapis.com
  logging.googleapis.com
)

# Plan: leitura de configuração e de políticas IAM. Não lê dados do BigQuery,
# objetos dos buckets de dados nem valores de secrets.
PAPEIS_PLAN=(
  roles/viewer
  roles/iam.securityReviewer
  roles/bigquery.metadataViewer
)

# Apply: só os serviços que o Terraform gerencia hoje: buckets, BigQuery,
# secrets, imagens, SAs e Cloud Run Jobs. Outros serviços entram quando os
# módulos existirem. artifactregistry.admin nos dois ambientes: cada marca tem
# o repositório ingestao-<marca> em hml e em prd (o CD copia para prd a imagem
# testada em hml).
PAPEIS_APPLY=(
  roles/viewer
  roles/storage.admin
  roles/bigquery.admin
  roles/secretmanager.admin
  roles/iam.serviceAccountAdmin
  roles/run.admin
  roles/artifactregistry.admin
)

APLICAR=false
[[ "${2:-}" == "--apply" ]] && APLICAR=true

executar() {
  printf '+ %s\n' "$*" >&2
  if $APLICAR; then "$@"; fi
}

# 0 = existe; 1 = não existe (NOT_FOUND). Qualquer outro erro (ex.: permissão
# negada) interrompe o script: "sem permissão para ler" não é "não existe".
existe() {
  local saida
  if saida=$("$@" 2>&1 >/dev/null); then
    return 0
  fi
  if grep -qiE "NOT_FOUND|not found|does not exist|404" <<<"${saida}"; then
    return 1
  fi
  echo "ERRO ao verificar: $*" >&2
  echo "${saida}" >&2
  exit 1
}

# Roda com a conta de quem administra a IAM, nunca com impersonation de outra SA.
IMPERSONACAO=$(gcloud config get-value auth/impersonate_service_account 2>/dev/null || true)
if [[ -n "${IMPERSONACAO}" || -n "${CLOUDSDK_AUTH_IMPERSONATE_SERVICE_ACCOUNT:-}" ]]; then
  echo "Impersonation ativa (${IMPERSONACAO:-${CLOUDSDK_AUTH_IMPERSONATE_SERVICE_ACCOUNT}})." >&2
  echo "Rode com a sua conta: gcloud config unset auth/impersonate_service_account" >&2
  exit 1
fi

echo "Projeto: ${PROJETO} | conta: $(gcloud config get-value account 2>/dev/null) | repositório: ${REPOSITORIO} | modo: $($APLICAR && echo EXECUÇÃO || echo SIMULAÇÃO)"
echo

echo "== 1. APIs"
executar gcloud services enable "${APIS[@]}" --project="${PROJETO}"

echo "== 2. Bucket do estado do Terraform (versionado, 20 versões anteriores)"
if existe gcloud storage buckets describe "gs://${BUCKET_ESTADO}" --project="${PROJETO}"; then
  echo "   já existe"
else
  executar gcloud storage buckets create "gs://${BUCKET_ESTADO}" --project="${PROJETO}" \
    --location="${REGIAO}" --uniform-bucket-level-access --public-access-prevention
fi
executar gcloud storage buckets update "gs://${BUCKET_ESTADO}" --project="${PROJETO}" \
  --versioning --lifecycle-file="$(dirname "$0")/../../config/tfstate-lifecycle.json"

echo "== 3. Pool de identidades"
if existe gcloud iam workload-identity-pools describe "${POOL}" --project="${PROJETO}" --location=global; then
  echo "   já existe"
else
  executar gcloud iam workload-identity-pools create "${POOL}" \
    --project="${PROJETO}" --location=global \
    --display-name="GitHub Actions" \
    --description="Identidades dos workflows do GitHub"
fi

echo "== 4. Provider OIDC, restrito ao repositório"
if existe gcloud iam workload-identity-pools providers describe "${PROVIDER}" --project="${PROJETO}" --location=global --workload-identity-pool="${POOL}"; then
  echo "   já existe"
else
  executar gcloud iam workload-identity-pools providers create-oidc "${PROVIDER}" \
    --project="${PROJETO}" --location=global --workload-identity-pool="${POOL}" \
    --display-name="${REPOSITORIO}" \
    --issuer-uri="https://token.actions.githubusercontent.com" \
    --attribute-mapping="google.subject=assertion.sub,attribute.repository=assertion.repository,attribute.repository_owner=assertion.repository_owner,attribute.ref=assertion.ref" \
    --attribute-condition="assertion.repository == '${REPOSITORIO}'"
fi

echo "== 5. Service accounts do pipeline"
for par in "${SA_PLAN}|CI/CD: terraform plan|Leitura para o terraform plan nos pull requests" \
           "${SA_APPLY}|CI/CD: terraform apply|Aplica o Terraform após o merge na main (environment ${AMBIENTE})"; do
  IFS='|' read -r sa nome desc <<<"${par}"
  if existe gcloud iam service-accounts describe "${sa}@${PROJETO}.iam.gserviceaccount.com" --project="${PROJETO}"; then
    echo "   ${sa}: já existe"
  else
    executar gcloud iam service-accounts create "${sa}" --project="${PROJETO}" \
      --display-name="${nome}" --description="${desc}"
  fi
done

echo "== 6. Papéis no projeto"
for papel in "${PAPEIS_PLAN[@]}"; do
  executar gcloud projects add-iam-policy-binding "${PROJETO}" \
    --member="serviceAccount:${SA_PLAN_EMAIL}" --role="${papel}" --condition=None --quiet >/dev/null
done
for papel in "${PAPEIS_APPLY[@]}"; do
  executar gcloud projects add-iam-policy-binding "${PROJETO}" \
    --member="serviceAccount:${SA_APPLY_EMAIL}" --role="${papel}" --condition=None --quiet >/dev/null
done

echo "== 7. Estado do Terraform"
# O plan lê o estado e grava o lock; o apply já tem storage.admin no projeto.
executar gcloud storage buckets add-iam-policy-binding "gs://${BUCKET_ESTADO}" \
  --project="${PROJETO}" \
  --member="serviceAccount:${SA_PLAN_EMAIL}" --role="roles/storage.objectUser" >/dev/null

echo "== 8. Quem pode usar cada SA"
# Plan: qualquer workflow do repositório (inclusive PRs).
executar gcloud iam service-accounts add-iam-policy-binding "${SA_PLAN_EMAIL}" \
  --project="${PROJETO}" --role="roles/iam.workloadIdentityUser" \
  --member="principalSet://iam.googleapis.com/${POOL_ID}/attribute.repository/${REPOSITORIO}" >/dev/null
# Apply: só jobs que rodam no environment do GitHub "${AMBIENTE}" (restrito à main).
executar gcloud iam service-accounts add-iam-policy-binding "${SA_APPLY_EMAIL}" \
  --project="${PROJETO}" --role="roles/iam.workloadIdentityUser" \
  --member="principal://iam.googleapis.com/${POOL_ID}/subject/${SUB_REPOSITORIO}:environment:${AMBIENTE}" >/dev/null

echo
echo "Valores para os workflows (terraform.yml e cd-ingestao.yml):"
echo "  WIF_PROVIDER=${POOL_ID}/providers/${PROVIDER}"
echo "  SA_PLAN=${SA_PLAN_EMAIL}"
echo "  SA_APPLY=${SA_APPLY_EMAIL}"
