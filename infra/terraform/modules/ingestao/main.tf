# Tudo o que uma ingestão precisa num ambiente, a partir do ingestao.yaml dela
#: dataset bronze, tabelas (schema do engenheiro + colunas técnicas
# da plataforma), secrets vazios e o Cloud Run Job. A ingestão roda
# com a SA da marca, que já tem acesso ao bucket landing da marca.
#
# A IMAGEM do Job é do CD: o Terraform cria o Job com um placeholder e depois
# ignora a imagem (lifecycle.ignore_changes). Os valores dos secrets são
# cadastrados por uma pessoa e ficam fora do Terraform.

locals {
  m = var.manifesto

  # A pasta é ingestion/batch/<marca>/<fonte>: o nível acima da fonte é a marca.
  # split em "/" (e não dirname/basename, que no Windows trabalham com "\").
  pasta_marca = reverse(split("/", var.pasta))[1]
  manifesto   = "ingestion/batch/${local.pasta_marca}/${var.fonte}/ingestao.yaml"

  # Listas e mapas opcionais do manifesto: ausente ou vazio (null) viram vazio.
  tabelas  = { for t in flatten([try(local.m.tabelas, [])]) : t.nome => t if t != null }
  segredos = [for s in flatten([try(local.m.segredos, [])]) : s if s != null]

  recursos_padrao = {
    cpu         = "1"
    memoria     = "512Mi"
    timeout     = "3600s"
    tentativas  = 0
    tasks       = 1
    paralelismo = 1
  }
  recursos = try(merge(local.recursos_padrao, local.m.recursos), local.recursos_padrao)

  # rede: privada = a fonte só é alcançável pela rede interna (ex.: SQL Server
  # on-premises pela VPN). O Job sai pela sub-rede do ambiente (Direct VPC
  # egress), só para faixas privadas; o resto (APIs do Google) sai direto.
  rede_privada = try(local.m.rede, null) == "privada"

  # Nomes do Cloud Run só aceitam hífen.
  nome_job = "conector-${replace(var.fonte, "_", "-")}-${local.m.marca}"

  rotulos = {
    ambiente = var.ambiente
    marca    = local.m.marca
    dominio  = local.m.dominio
    pipeline = "ingestao_${var.fonte}"
    dono     = local.m.dono
  }

  # Colunas técnicas de toda tabela bronze. Quem
  # preenche é o código da ingestão. _ingested_at é a coluna de partição.
  colunas_tecnicas = [
    { name = "_ingested_at", type = "TIMESTAMP", mode = "REQUIRED", description = "Momento da gravação na bronze (UTC); coluna de particionamento" },
    { name = "_source", type = "STRING", mode = "REQUIRED", description = "Identificador da fonte" },
    { name = "_ingestion_mode", type = "STRING", mode = "REQUIRED", description = "batch, stream ou cdc" },
    { name = "_batch_id", type = "STRING", mode = "REQUIRED", description = "Identificador da carga (o mesmo do caminho na landing)" },
    { name = "_op", type = "STRING", mode = "NULLABLE", description = "I (inclusão), U (alteração) ou D (exclusão), quando a origem informa" },
    { name = "cod_empresa", type = "STRING", mode = "REQUIRED", description = "Marca dona do dado; base do controle de acesso por linha" },
  ]

  # Variáveis do manifesto + as da plataforma (as da plataforma têm prioridade).
  # Os secrets entram pelo NOME (SECRET_<SUFIXO>); o código lê o valor no
  # Secret Manager. Assim o Job não depende de o secret já ter versão.
  variaveis = merge(
    try(merge({}, local.m.variaveis), {}),
    { for s in local.segredos : "SECRET_${upper(replace(s, "-", "_"))}" => "${local.m.marca}-${var.fonte}-${s}" },
    {
      PROJETO        = var.projeto
      AMBIENTE       = var.ambiente
      MARCA          = local.m.marca
      FONTE          = var.fonte
      DOMINIO        = local.m.dominio
      DONO           = local.m.dono
      DATASET_BRONZE = google_bigquery_dataset.bronze.dataset_id
      BUCKET_LANDING = var.marca.bucket_landing
    },
  )
}

# --- Dados ---------------------------------------------------------------------

resource "google_bigquery_dataset" "bronze" {
  project                    = var.projeto
  dataset_id                 = "${local.m.marca}_bronze_${var.fonte}"
  location                   = var.localizacao_bigquery
  description                = "Bronze do ${try(local.m.nome_exibicao, var.fonte)} (marca ${local.m.marca})"
  max_time_travel_hours      = "168"
  delete_contents_on_destroy = false
  labels                     = local.rotulos

  lifecycle {
    prevent_destroy = true

    precondition {
      condition     = try(local.m.fonte, null) == var.fonte
      error_message = "${local.manifesto}: 'fonte' deve ser igual ao nome da pasta (${var.fonte})."
    }
    precondition {
      condition     = try(local.m.marca, null) == local.pasta_marca
      error_message = "${local.manifesto}: 'marca' deve ser igual à pasta da marca (${local.pasta_marca})."
    }
    precondition {
      condition     = var.marca != null
      error_message = "${local.manifesto}: a marca '${try(local.m.marca, "")}' não está cadastrada neste ambiente (bloco module \"marca_${try(local.m.marca, "")}\" em envs/<ambiente>/main.tf e marcas_ingestao em ingestoes.tf)."
    }
    precondition {
      condition     = can(regex("^[a-z][a-z0-9_]{1,30}$", try(local.m.dominio, "")))
      error_message = "${local.manifesto}: dominio em snake_case minúsculo (ex.: comercial, financeiro, pessoas, pesquisas)."
    }
  }
}

resource "google_bigquery_table" "tabela" {
  for_each = local.tabelas

  project             = var.projeto
  dataset_id          = google_bigquery_dataset.bronze.dataset_id
  table_id            = each.key
  description         = try(each.value.descricao, null)
  deletion_protection = true
  labels              = local.rotulos

  time_partitioning {
    type  = "DAY"
    field = "_ingested_at"
  }

  schema = jsonencode(concat(
    jsondecode(file("${var.pasta}/schemas/${each.key}.json")),
    local.colunas_tecnicas,
  ))

  # Tabela bronze guarda o histórico da fonte: remover exige mudar o código de propósito.
  lifecycle {
    prevent_destroy = true
  }
}

resource "google_bigquery_dataset_iam_member" "bronze_ingest" {
  project    = var.projeto
  dataset_id = google_bigquery_dataset.bronze.dataset_id
  role       = "roles/bigquery.dataEditor"
  member     = var.marca.sa_ingest_member
}

# --- Credenciais ---------------------------------------------------------------

resource "google_secret_manager_secret" "credencial" {
  for_each = toset(local.segredos)

  project   = var.projeto
  secret_id = "${local.m.marca}-${var.fonte}-${each.key}"
  labels    = local.rotulos

  replication {
    user_managed {
      replicas {
        location = var.regiao
      }
    }
  }

  # Apagar o secret apaga todas as versões (a credencial cadastrada à mão).
  # Tirar um item de "segredos:" ou a ingestão de um ambiente faz o plano
  # falhar aqui: a remoção é feita à mão, com confirmação.
  lifecycle {
    prevent_destroy = true
  }
}

resource "google_secret_manager_secret_iam_member" "credencial_ingest" {
  for_each = google_secret_manager_secret.credencial

  project   = var.projeto
  secret_id = each.value.secret_id
  role      = "roles/secretmanager.secretAccessor"
  member    = var.marca.sa_ingest_member
}

# --- Execução --------------------------------------------------------------------

resource "google_cloud_run_v2_job" "conector" {
  project             = var.projeto
  location            = var.regiao
  name                = local.nome_job
  deletion_protection = true
  labels              = local.rotulos

  template {
    labels      = local.rotulos
    task_count  = local.recursos.tasks
    parallelism = local.recursos.paralelismo

    template {
      # Sempre explícita; nunca a SA padrão do Compute Engine.
      service_account = var.marca.sa_ingest_email
      timeout         = local.recursos.timeout
      max_retries     = local.recursos.tentativas

      # Direct VPC egress exige a 2ª geração; sem rede, fica o padrão.
      execution_environment = local.rede_privada ? "EXECUTION_ENVIRONMENT_GEN2" : null

      dynamic "vpc_access" {
        for_each = local.rede_privada ? [var.rede] : []
        content {
          egress = "PRIVATE_RANGES_ONLY"
          network_interfaces {
            network    = vpc_access.value.network
            subnetwork = vpc_access.value.subnetwork
          }
        }
      }

      containers {
        image = var.imagem_inicial

        resources {
          limits = {
            cpu    = local.recursos.cpu
            memory = local.recursos.memoria
          }
        }

        dynamic "env" {
          for_each = local.variaveis
          content {
            name  = env.key
            value = env.value
          }
        }
      }
    }
  }

  lifecycle {
    precondition {
      condition     = !local.rede_privada || var.rede != null
      error_message = "${local.manifesto}: 'rede: privada', mas este ambiente não tem a sub-rede configurada (local.rede_vpc em envs/<ambiente>/main.tf)."
    }

    # A imagem é trocada pelo CD a cada deploy; o Terraform não deve desfazer.
    ignore_changes = [
      template[0].template[0].containers[0].image,
      client,
      client_version,
    ]
  }

  depends_on = [
    google_bigquery_dataset_iam_member.bronze_ingest,
    google_secret_manager_secret_iam_member.credencial_ingest,
  ]
}

# Quem pode mandar o Job rodar, inclusive com outras variáveis (o orquestrador).
resource "google_cloud_run_v2_job_iam_member" "executor" {
  for_each = toset(var.executores)

  project  = var.projeto
  location = var.regiao
  name     = google_cloud_run_v2_job.conector.name
  role     = "roles/run.jobsExecutorWithOverrides"
  member   = each.value
}
