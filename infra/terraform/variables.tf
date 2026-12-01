variable "project_id" {
  description = "Projeto GCP do ambiente."
  type        = string
}

variable "region" {
  description = "Região dos recursos."
  type        = string
  default     = "us-central1"
}

variable "ambiente" {
  description = "Nome do ambiente (hml, prd)."
  type        = string

  validation {
    condition     = contains(["hml", "prd"], var.ambiente)
    error_message = "ambiente deve ser hml ou prd."
  }
}
