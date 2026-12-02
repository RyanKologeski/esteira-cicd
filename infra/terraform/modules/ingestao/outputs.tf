output "job" {
  value = google_cloud_run_v2_job.ingestao.name
}

output "dataset" {
  value = google_bigquery_dataset.bronze.dataset_id
}

output "service_account" {
  value = google_service_account.ingestao.email
}
