output "bucket" {
  value = google_storage_bucket.dados.name
}

output "dataset" {
  value = google_bigquery_dataset.esteira.dataset_id
}

output "tabela" {
  value = google_bigquery_table.execucoes.table_id
}

output "job_service_account" {
  value = google_service_account.job.email
}
