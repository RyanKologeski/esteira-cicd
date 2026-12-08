output "marcas" {
  description = "SA de ingestão, bucket landing e repositório de imagens de cada marca."
  value = {
    for marca, m in local.marcas_ingestao : marca => {
      sa_ingest      = m.sa_ingest_email
      bucket_landing = m.bucket_landing
      repositorio    = m.repositorio
    }
  }
}

output "tabela_controle_cargas" {
  description = "Tabela de controle de cargas."
  value       = module.plataforma.tabela_controle_cargas
}

output "ingestoes" {
  description = "Job, dataset bronze e tabelas de cada ingestão, pela chave <marca>/<fonte>."
  value = {
    for ingestao, m in module.ingestao : ingestao => {
      job         = m.job
      dataset     = m.dataset_bronze
      tabelas     = m.tabelas
      repositorio = m.repositorio
    }
  }
}
