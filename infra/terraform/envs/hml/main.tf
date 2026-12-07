# Ambiente de homologação: projeto esteira-cicd-hml.
# Credenciais: localmente, ADC (ou GOOGLE_OAUTH_ACCESS_TOKEN); no CI, Workload
# Identity Federation. Nenhuma service account ou chave fixada no código.

locals {
  projeto              = "esteira-cicd-hml"
  ambiente             = "hml"
  regiao               = "us-central1"
  localizacao_bigquery = "US"
  dono                 = "engenharia-dados"

  # Sub-rede para as ingestões com "rede: privada" no manifesto (fontes que só
  # respondem na rede interna). Este laboratório não tem VPC: null faz o plano
  # falhar com mensagem clara se alguma ingestão pedir rede privada.
  # Formato: { network = "projects/<p>/global/networks/<vpc>",
  #            subnetwork = "projects/<p>/regions/<r>/subnetworks/<sub>" }
  rede_vpc = null

  # SA do CD (bootstrap, fora do Terraform): implanta os Cloud Run Jobs.
  sa_cicd_apply_member = "serviceAccount:sa-cicd-apply@esteira-cicd-hml.iam.gserviceaccount.com"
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

  # A sa-cicd-apply de prd copia as imagens testadas aqui para o repositório
  # da mesma marca em prd.
  leitores_imagens = ["serviceAccount:sa-cicd-apply@esteira-cicd-prd.iam.gserviceaccount.com"]
}

# As ingestões (fontes) não ficam aqui: cada ingestion/batch/<marca>/<fonte>/ingestao.yaml
# vira um módulo "ingestao" em ingestoes.tf.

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
