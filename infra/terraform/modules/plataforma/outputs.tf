output "tabela_controle_cargas" {
  description = "Tabela de controle de cargas (projeto.dataset.tabela)."
  value       = "${var.projeto}.${google_bigquery_dataset.ops_ingestao.dataset_id}.${google_bigquery_table.controle_cargas.table_id}"
}
