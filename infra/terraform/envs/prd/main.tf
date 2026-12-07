# Ambiente de produção: projeto esteira-cicd-prd.
# Credenciais: localmente, ADC (ou GOOGLE_OAUTH_ACCESS_TOKEN); no CI, Workload
# Identity Federation. Nenhuma service account ou chave fixada no código.
#
# Mesmos módulos de envs/hml. Cada marca tem o próprio repositório de imagens
# (ingestao-<marca>); o CD copia para cá a imagem testada em hml, com o mesmo
# digest.

locals {
  projeto              = "esteira-cicd-prd"
  ambiente             = "prd"
  regiao               = "us-central1"
  localizacao_bigquery = "US"
  dono                 = "engenharia-dados"

  # Sub-rede para as ingestões com "rede: privada" (ver envs/hml/main.tf).
  rede_vpc = null

  # SA do CD em prd (bootstrap, fora do Terraform): implanta os Cloud Run Jobs.
  sa_cicd_apply_member = "serviceAccount:sa-cicd-apply@esteira-cicd-prd.iam.gserviceaccount.com"
}

provider "google" {
  project = local.projeto
  region  = local.regiao

  # Os rótulos seguem só a convenção da plataforma (ambiente, marca,
  # dominio, pipeline, dono).
  add_terraform_attribution_label = false
}

# --- Marcas -------------------------------------------------------------------

module "marca_lab" {
  source = "../../modules/marca"

  projeto  = local.projeto
  ambiente = local.ambiente
  marca    = "lab"
  regiao   = local.regiao
  dono     = local.dono

  implantadores = [local.sa_cicd_apply_member]
}

# As ingestões ficam em ingestoes.tf, descobertas pelos manifestos.

# --- Plataforma (compartilhado) -----------------------------------------------

module "plataforma" {
  source = "../../modules/plataforma"

  projeto              = local.projeto
  ambiente             = local.ambiente
  localizacao_bigquery = local.localizacao_bigquery
  dono                 = local.dono

  marcas = {
    lab = { sa_ingest_member = module.marca_lab.sa_ingest_member }
  }
}
