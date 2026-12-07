output "sa_ingest_email" {
  description = "E-mail da service account de ingestão da marca."
  value       = google_service_account.ingest.email
}

output "sa_ingest_member" {
  description = "Membro IAM da service account de ingestão (serviceAccount:...)."
  value       = google_service_account.ingest.member
}

output "bucket_landing" {
  description = "Nome do bucket landing da marca."
  value       = google_storage_bucket.landing.name
}

output "repositorio" {
  description = "Endereço do repositório de imagens da marca (<região>-docker.pkg.dev/<projeto>/ingestao-<marca>)."
  value       = "${google_artifact_registry_repository.ingestao.location}-docker.pkg.dev/${var.projeto}/${google_artifact_registry_repository.ingestao.repository_id}"
}
