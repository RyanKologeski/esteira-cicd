# Tudo o que uma ingestão precisa num ambiente, a partir do ingestao.yaml dela:
# SA dedicada, dataset bronze, tabelas (schema do engenheiro + colunas da plataforma),
# permissões e o Cloud Run Job. A IMAGEM do Job é do CD: o Terraform cria com um
# placeholder e depois ignora a imagem (lifecycle.ignore_changes).

locals {
  recursos = merge(
    { cpu = "1", memoria = "512Mi", timeout = "600s", tentativas = 0 },
    try(var.manifesto.recursos, {}),
  )

  labels = {
    ambiente   = var.ambiente
    ingestao   = var.nome
    dominio    = var.manifesto.dominio
    dono       = var.manifesto.dono
    gerenciado = "terraform"
  }

  # Colunas que toda tabela bronze tem (preenchidas pelo carga_bigquery do template).
  colunas_plataforma = [
    { name = "_data_referencia", type = "DATE", mode = "REQUIRED", description = "Data de referência da carga (partição)" },
    { name = "_execucao_id", type = "STRING", mode = "REQUIRED", description = "Execução do Cloud Run que gravou a linha" },
    { name = "_versao", type = "STRING", mode = "REQUIRED", description = "SHA do commit da imagem" },
    { name = "_ingerido_em", type = "TIMESTAMP", mode = "REQUIRED", description = "Momento da gravação (UTC)" },
  ]

  # Variáveis do manifesto + as da plataforma (as da plataforma têm prioridade).
  env = merge(try(var.manifesto.variaveis, {}), {
    PROJECT_ID = var.project_id
    AMBIENTE   = var.ambiente
    DATASET    = google_bigquery_dataset.bronze.dataset_id
  })
}

resource "google_service_account" "ingestao" {
  account_id   = "ing-${var.nome}"
  display_name = "Ingestão ${var.nome} (${var.ambiente})"
  description  = var.manifesto.descricao

  lifecycle {
    precondition {
      condition     = var.manifesto.nome == var.nome
      error_message = "ingestoes/${var.nome}/ingestao.yaml: 'nome' deve ser igual ao nome da pasta."
    }
  }
}

resource "google_bigquery_dataset" "bronze" {
  dataset_id                 = "bronze_${var.nome}"
  location                   = "US"
  description                = var.manifesto.descricao
  delete_contents_on_destroy = var.ambiente != "prd"
  labels                     = local.labels
}

resource "google_bigquery_table" "tabela" {
  for_each = toset(var.manifesto.tabelas)

  dataset_id          = google_bigquery_dataset.bronze.dataset_id
  table_id            = each.key
  deletion_protection = var.ambiente == "prd"
  labels              = local.labels

  time_partitioning {
    type  = "DAY"
    field = "_data_referencia"
  }

  schema = jsonencode(concat(
    jsondecode(file("${var.pasta}/schemas/${each.key}.json")),
    local.colunas_plataforma,
  ))
}

resource "google_bigquery_dataset_iam_member" "grava_bronze" {
  dataset_id = google_bigquery_dataset.bronze.dataset_id
  role       = "roles/bigquery.dataEditor"
  member     = google_service_account.ingestao.member
}

# Load/query jobs (carga idempotente por partição) exigem jobUser no projeto.
resource "google_project_iam_member" "job_user" {
  project = var.project_id
  role    = "roles/bigquery.jobUser"
  member  = google_service_account.ingestao.member
}

resource "google_cloud_run_v2_job" "ingestao" {
  name                = "ingestao-${var.nome}"
  location            = var.region
  deletion_protection = false # lab; na FSB, true em prd
  labels              = local.labels

  template {
    labels     = local.labels
    task_count = 1

    template {
      service_account = google_service_account.ingestao.email
      timeout         = local.recursos.timeout
      max_retries     = local.recursos.tentativas

      containers {
        image = var.imagem_inicial

        resources {
          limits = {
            cpu    = local.recursos.cpu
            memory = local.recursos.memoria
          }
        }

        dynamic "env" {
          for_each = local.env
          content {
            name  = env.key
            value = env.value
          }
        }
      }
    }
  }

  lifecycle {
    # A imagem é trocada pelo CD a cada deploy; o Terraform não deve desfazer.
    ignore_changes = [
      template[0].template[0].containers[0].image,
      client,
      client_version,
    ]
  }

  depends_on = [
    google_bigquery_dataset_iam_member.grava_bronze,
    google_project_iam_member.job_user,
  ]
}
