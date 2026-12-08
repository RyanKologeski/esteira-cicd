# Recursos compartilhados da plataforma num ambiente: controle de cargas
# (com RLS por marca). As imagens ficam no repositório de cada marca (módulo marca).

locals {
  rotulos = {
    ambiente = var.ambiente
    marca    = "plataforma"
    dominio  = "plataforma"
    pipeline = "ingestao"
    dono     = var.dono
  }
}

# --- Controle de cargas -------------------------------------------------------

resource "google_bigquery_dataset" "ops_ingestao" {
  project                    = var.projeto
  dataset_id                 = "ops_ingestao"
  location                   = var.localizacao_bigquery
  description                = "Controle e operação da ingestão da plataforma"
  max_time_travel_hours      = "168"
  delete_contents_on_destroy = false
  labels                     = local.rotulos

  lifecycle {
    prevent_destroy = true
  }
}

resource "google_bigquery_table" "controle_cargas" {
  project             = var.projeto
  dataset_id          = google_bigquery_dataset.ops_ingestao.dataset_id
  table_id            = "controle_cargas"
  description         = "Controle de lotes de ingestão de todas as marcas"
  deletion_protection = true
  labels              = local.rotulos
  schema              = file("${path.module}/schemas/controle_cargas.json")
  clustering          = ["cod_empresa", "fonte", "objeto"]

  time_partitioning {
    type  = "DAY"
    field = "dt_carga"
  }

  table_constraints {
    primary_key {
      columns = ["batch_id"]
    }
  }

  lifecycle {
    prevent_destroy = true
  }
}

# Cada marca só vê e altera os próprios lotes. Quem não está em nenhuma
# política não vê linhas.
resource "google_bigquery_row_access_policy" "ingest" {
  for_each = var.marcas

  project          = var.projeto
  dataset_id       = google_bigquery_dataset.ops_ingestao.dataset_id
  table_id         = google_bigquery_table.controle_cargas.table_id
  policy_id        = "rap_${each.key}_ingest"
  filter_predicate = "cod_empresa = '${each.key}'"
  grantees         = [each.value.sa_ingest_member]
}

# Leitores dos lotes da marca (ex.: a silver do Dataform, que descobre a última
# carga completa das tabelas incrementais). Política própria, separada da de
# ingestão: assim incluir um leitor só cria recursos, sem recriar a política
# da SA de ingestão.
resource "google_bigquery_row_access_policy" "leitura" {
  for_each = { for marca, cfg in var.marcas : marca => cfg if length(cfg.leitores) > 0 }

  project          = var.projeto
  dataset_id       = google_bigquery_dataset.ops_ingestao.dataset_id
  table_id         = google_bigquery_table.controle_cargas.table_id
  policy_id        = "rap_${each.key}_leitura"
  filter_predicate = "cod_empresa = '${each.key}'"
  grantees         = each.value.leitores
}

resource "google_bigquery_dataset_iam_member" "ops_leitura" {
  for_each = merge([
    for marca, cfg in var.marcas : { for membro in cfg.leitores : "${marca}/${membro}" => membro }
  ]...)

  project    = var.projeto
  dataset_id = google_bigquery_dataset.ops_ingestao.dataset_id
  role       = "roles/bigquery.dataViewer"
  member     = each.value
}

resource "google_bigquery_dataset_iam_member" "ops_ingest" {
  for_each = var.marcas

  project    = var.projeto
  dataset_id = google_bigquery_dataset.ops_ingestao.dataset_id
  role       = "roles/bigquery.dataEditor"
  member     = each.value.sa_ingest_member
}
