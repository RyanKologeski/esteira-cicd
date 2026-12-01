locals {
  labels = {
    ambiente   = var.ambiente
    gerenciado = "terraform"
    projeto    = "esteira-cicd"
  }
}

# Service account com que o Cloud Run Job roda (menor privilégio: só o bucket e o dataset dele).
resource "google_service_account" "job" {
  account_id   = "sa-job-${var.ambiente}"
  display_name = "Cloud Run Job (${var.ambiente})"
}

# --- GCS ---------------------------------------------------------------------

resource "google_storage_bucket" "dados" {
  name                        = "${var.project_id}-dados-${var.ambiente}"
  location                    = var.region
  uniform_bucket_level_access = true
  public_access_prevention    = "enforced"
  force_destroy               = var.ambiente != "prd"
  labels                      = local.labels

  lifecycle_rule {
    condition {
      age = 30
    }
    action {
      type = "Delete"
    }
  }
}

resource "google_storage_bucket_iam_member" "job_grava_bucket" {
  bucket = google_storage_bucket.dados.name
  role   = "roles/storage.objectCreator"
  member = "serviceAccount:${google_service_account.job.email}"
}

# --- BigQuery ----------------------------------------------------------------

resource "google_bigquery_dataset" "esteira" {
  dataset_id                 = "esteira_${var.ambiente}"
  location                   = "US"
  description                = "Dataset da esteira CI/CD (${var.ambiente})"
  delete_contents_on_destroy = var.ambiente != "prd"
  labels                     = local.labels
}

resource "google_bigquery_table" "execucoes" {
  dataset_id          = google_bigquery_dataset.esteira.dataset_id
  table_id            = "execucoes"
  deletion_protection = var.ambiente == "prd"
  labels              = local.labels

  time_partitioning {
    type  = "DAY"
    field = "executado_em"
  }

  schema = jsonencode([
    { name = "execucao_id", type = "STRING", mode = "REQUIRED" },
    { name = "ambiente", type = "STRING", mode = "REQUIRED" },
    { name = "versao", type = "STRING", mode = "REQUIRED" },
    { name = "executado_em", type = "TIMESTAMP", mode = "REQUIRED" },
  ])
}

resource "google_bigquery_dataset_iam_member" "job_edita_dataset" {
  dataset_id = google_bigquery_dataset.esteira.dataset_id
  role       = "roles/bigquery.dataEditor"
  member     = "serviceAccount:${google_service_account.job.email}"
}
