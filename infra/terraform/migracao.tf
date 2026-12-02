# Migração para o modelo de manifesto: os recursos do modelo antigo (job "esteira" e a
# primeira versão da swapi) saem do Terraform SEM serem destruídos (destroy = false).
# Eles continuam no GCP e são apagados à parte, com decisão explícita.
# Depois que todos os ambientes aplicarem, este arquivo pode ser removido.

removed {
  from = google_service_account.job
  lifecycle { destroy = false }
}

removed {
  from = google_storage_bucket.dados
  lifecycle { destroy = false }
}

removed {
  from = google_storage_bucket_iam_member.job_grava_bucket
  lifecycle { destroy = false }
}

removed {
  from = google_bigquery_dataset.esteira
  lifecycle { destroy = false }
}

removed {
  from = google_bigquery_table.execucoes
  lifecycle { destroy = false }
}

removed {
  from = google_bigquery_dataset_iam_member.job_edita_dataset
  lifecycle { destroy = false }
}

removed {
  from = google_service_account.swapi
  lifecycle { destroy = false }
}

removed {
  from = google_bigquery_dataset.swapi
  lifecycle { destroy = false }
}

removed {
  from = google_bigquery_table.swapi
  lifecycle { destroy = false }
}

removed {
  from = google_bigquery_dataset_iam_member.swapi_edita_dataset
  lifecycle { destroy = false }
}
