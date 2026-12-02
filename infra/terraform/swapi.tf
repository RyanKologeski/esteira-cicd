# Ingestão SWAPI: dataset bronze, tabelas (schema versionado aqui) e SA dedicada.
# Cada ingestão tem a própria SA: se uma for comprometida, só alcança o próprio dataset.

locals {
  swapi_metadados = [
    { name = "payload_json", type = "STRING", mode = "REQUIRED", description = "Registro original completo da API" },
    { name = "_execucao_id", type = "STRING", mode = "REQUIRED", description = "ID da execução do job" },
    { name = "_versao", type = "STRING", mode = "REQUIRED", description = "SHA do commit que gerou a carga" },
    { name = "_ingerido_em", type = "TIMESTAMP", mode = "REQUIRED", description = "Momento da ingestão (UTC)" },
  ]

  swapi_tabelas = {
    pessoas = {
      descricao = "SWAPI /people (bronze, append por execução)"
      colunas = [
        "name", "height", "mass", "hair_color", "skin_color", "eye_color",
        "birth_year", "gender", "homeworld", "url", "created", "edited",
      ]
    }
    planetas = {
      descricao = "SWAPI /planets (bronze, append por execução)"
      colunas = [
        "name", "rotation_period", "orbital_period", "diameter", "climate", "gravity",
        "terrain", "surface_water", "population", "url", "created", "edited",
      ]
    }
  }
}

resource "google_service_account" "swapi" {
  account_id   = "sa-swapi-${var.ambiente}"
  display_name = "Ingestão SWAPI (${var.ambiente})"
}

resource "google_bigquery_dataset" "swapi" {
  dataset_id                 = "swapi_${var.ambiente}"
  location                   = "US"
  description                = "Bronze da SWAPI (${var.ambiente})"
  delete_contents_on_destroy = var.ambiente != "prd"
  labels                     = merge(local.labels, { ingestao = "swapi", camada = "bronze" })
}

resource "google_bigquery_table" "swapi" {
  for_each = local.swapi_tabelas

  dataset_id          = google_bigquery_dataset.swapi.dataset_id
  table_id            = each.key
  description         = each.value.descricao
  deletion_protection = var.ambiente == "prd"
  labels              = merge(local.labels, { ingestao = "swapi", camada = "bronze" })

  time_partitioning {
    type  = "DAY"
    field = "_ingerido_em"
  }

  schema = jsonencode(concat(
    [for c in each.value.colunas : { name = c, type = "STRING", mode = "NULLABLE" }],
    local.swapi_metadados,
  ))
}

resource "google_bigquery_dataset_iam_member" "swapi_edita_dataset" {
  dataset_id = google_bigquery_dataset.swapi.dataset_id
  role       = "roles/bigquery.dataEditor"
  member     = "serviceAccount:${google_service_account.swapi.email}"
}

output "swapi_dataset" {
  value = google_bigquery_dataset.swapi.dataset_id
}

output "swapi_service_account" {
  value = google_service_account.swapi.email
}
