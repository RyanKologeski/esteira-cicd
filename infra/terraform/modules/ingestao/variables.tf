variable "nome" {
  description = "Nome da ingestão (= nome da pasta em ingestoes/)."
  type        = string

  validation {
    condition     = can(regex("^[a-z][a-z0-9]{1,19}$", var.nome))
    error_message = "Nome da ingestão: [a-z0-9], começando por letra, 2 a 20 caracteres."
  }
}

variable "manifesto" {
  description = "Conteúdo do ingestao.yaml (yamldecode)."
  type        = any
}

variable "pasta" {
  description = "Caminho da pasta da ingestão (para ler schemas/)."
  type        = string
}

variable "project_id" {
  type = string
}

variable "region" {
  type = string
}

variable "ambiente" {
  type = string
}

variable "imagem_inicial" {
  description = "Imagem usada só na criação do Job; depois o CD assume a imagem."
  type        = string
  default     = "us-docker.pkg.dev/cloudrun/container/job:latest"
}
