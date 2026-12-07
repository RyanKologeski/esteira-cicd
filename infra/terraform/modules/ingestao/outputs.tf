output "dataset_bronze" {
  description = "ID do dataset bronze da fonte."
  value       = google_bigquery_dataset.bronze.dataset_id
}

output "tabelas" {
  description = "Tabelas bronze criadas a partir do manifesto."
  value       = keys(google_bigquery_table.tabela)
}

output "secrets" {
  description = "IDs dos secrets da credencial, por sufixo."
  value       = { for k, s in google_secret_manager_secret.credencial : k => s.secret_id }
}

output "job" {
  description = "Nome do Cloud Run Job."
  value       = google_cloud_run_v2_job.conector.name
}

output "repositorio" {
  description = "Repositório de imagens da marca, onde fica a imagem conector-<fonte>."
  value       = try(var.marca.repositorio, null)
}

output "marca" {
  description = "Marca dona da ingestão."
  value       = var.manifesto.marca
}
