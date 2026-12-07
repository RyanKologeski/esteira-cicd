variable "projeto" {
  description = "ID do projeto GCP."
  type        = string
}

variable "ambiente" {
  description = "Ambiente (hml ou prd)."
  type        = string
}

variable "localizacao_bigquery" {
  description = "Localização do dataset ops_ingestao."
  type        = string
}

variable "dono" {
  description = "Valor do rótulo dono."
  type        = string
}

variable "marcas" {
  description = "Marcas com acesso ao controle de cargas: código => membro IAM da SA de ingestão (lê e grava) e membros que só leem os lotes da marca (ex.: a SA de transformação)."
  type = map(object({
    sa_ingest_member = string
    leitores         = optional(list(string), [])
  }))
}
