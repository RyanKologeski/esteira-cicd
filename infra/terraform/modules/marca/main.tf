# Recursos de uma marca (empresa do ecossistema) num ambiente: identidade de
# ingestão, bucket landing e repositório de imagens. Isolamento por marca no
# recurso.

locals {
  rotulos = {
    ambiente = var.ambiente
    marca    = var.marca
    dominio  = "plataforma"
    pipeline = "ingestao"
    dono     = var.dono
  }
}

resource "google_service_account" "ingest" {
  project      = var.projeto
  account_id   = "sa-${var.marca}-ingest"
  display_name = coalesce(var.sa_nome_exibicao, "Ingestão ${var.marca}")
  description  = coalesce(var.sa_descricao, "Conectores de ingestão da marca ${var.marca}")
}

resource "google_storage_bucket" "landing" {
  project                     = var.projeto
  name                        = "esteira-cicd-${var.ambiente}-${var.marca}-landing"
  location                    = upper(var.regiao)
  storage_class               = "STANDARD"
  uniform_bucket_level_access = true
  public_access_prevention    = "enforced"
  force_destroy               = false
  labels                      = var.landing_rotulos != null ? var.landing_rotulos : local.rotulos

  soft_delete_policy {
    retention_duration_seconds = var.landing_soft_delete_dias * 86400
  }

  # Só declarado quando ligado: o bucket sem o bloco já é sem versionamento.
  dynamic "versioning" {
    for_each = var.landing_versionamento ? [true] : []
    content {
      enabled = true
    }
  }

  # Só com versionamento: apaga as versões substituídas depois de N dias.
  dynamic "lifecycle_rule" {
    for_each = var.landing_apagar_versoes_antigas_dias == null ? [] : [var.landing_apagar_versoes_antigas_dias]
    content {
      action {
        type = "Delete"
      }
      condition {
        days_since_noncurrent_time = lifecycle_rule.value
        with_state                 = "ARCHIVED"
      }
    }
  }

  # A landing guarda dado bruto com PII; nunca destruir pelo Terraform.
  lifecycle {
    prevent_destroy = true
  }
}

resource "google_storage_bucket_iam_member" "landing_ingest" {
  count = var.landing_conceder_acesso ? 1 : 0

  bucket = google_storage_bucket.landing.name
  role   = "roles/storage.objectUser"
  member = google_service_account.ingest.member
}

# Quem implanta os Cloud Run Jobs que rodam como a SA da marca precisa poder
# usá-la (actAs). Concedido só nesta SA, nunca no projeto.
resource "google_service_account_iam_member" "deploy_usa_ingest" {
  for_each = toset(var.implantadores)

  service_account_id = google_service_account.ingest.name
  role               = "roles/iam.serviceAccountUser"
  member             = each.value
}

# --- Imagens das ingestões da marca --------------------------------------------
# Em hml o CD constrói e grava aqui; em prd o CD COPIA a imagem testada em hml
# (mesmo digest) para o repositório da mesma marca.

resource "google_artifact_registry_repository" "ingestao" {
  project                = var.projeto
  location               = var.regiao
  repository_id          = "ingestao-${var.marca}"
  format                 = "DOCKER"
  description            = "Imagens das ingestões da marca ${var.marca}"
  labels                 = local.rotulos
  cleanup_policy_dry_run = false

  cleanup_policies {
    id     = "manter-10-recentes"
    action = "KEEP"
    most_recent_versions {
      keep_count = 10
    }
  }

  cleanup_policies {
    id     = "apagar-com-mais-de-90-dias"
    action = "DELETE"
    condition {
      older_than = "7776000s"
      tag_state  = "ANY"
    }
  }
}

# Quem lê as imagens de fora do projeto (ex.: a sa-cicd-apply de prd, que copia
# as imagens de hml).
resource "google_artifact_registry_repository_iam_member" "leitor" {
  for_each = toset(var.leitores_imagens)

  project    = var.projeto
  location   = google_artifact_registry_repository.ingestao.location
  repository = google_artifact_registry_repository.ingestao.name
  role       = "roles/artifactregistry.reader"
  member     = each.value
}
