variable "fonte" {
  description = "Código da fonte (= nome da pasta em ingestion/batch/<marca>/)."
  type        = string

  validation {
    condition     = can(regex("^[a-z][a-z0-9_]{1,30}$", var.fonte))
    error_message = "fonte (nome da pasta) deve estar em snake_case minúsculo, começando por letra."
  }
}

variable "manifesto" {
  description = "Conteúdo do ingestao.yaml (yamldecode). O contrato é conferido pelos testes em tests/."
  type        = any
}

variable "pasta" {
  description = "Caminho da pasta da ingestão, ingestion/batch/<marca>/<fonte> (para ler schemas/<tabela>.json)."
  type        = string
}

variable "projeto" {
  description = "ID do projeto GCP."
  type        = string
}

variable "ambiente" {
  description = "Ambiente (hml ou prd)."
  type        = string

  validation {
    condition     = contains(["hml", "prd"], var.ambiente)
    error_message = "ambiente deve ser hml ou prd."
  }
}

variable "regiao" {
  description = "Região do Cloud Run Job e da replicação dos secrets."
  type        = string
}

variable "localizacao_bigquery" {
  description = "Localização do dataset bronze."
  type        = string
}

variable "marca" {
  description = "Saídas do módulo marca da marca do manifesto; null se a marca não existe no ambiente."
  type = object({
    sa_ingest_email  = string
    sa_ingest_member = string
    bucket_landing   = string
    repositorio      = string
  })
}

variable "rede" {
  description = "Sub-rede da VPC compartilhada do ambiente, usada quando o manifesto pede 'rede: privada' (Direct VPC egress, só faixas privadas). null = ambiente sem rede privada."
  type = object({
    network    = string
    subnetwork = string
  })
  default = null
}

variable "imagem_inicial" {
  description = "Imagem usada só na criação do Job; depois o CD assume a imagem."
  type        = string
  default     = "us-docker.pkg.dev/cloudrun/container/job:latest"
}

variable "executores" {
  description = "Membros IAM que podem executar o Job (ex.: a SA do orquestrador)."
  type        = list(string)
  default     = []
}
