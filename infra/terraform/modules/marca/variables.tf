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

variable "marca" {
  description = "Código curto da marca, em minúsculas (ex.: lab, outra)."
  type        = string

  validation {
    condition     = can(regex("^[a-z][a-z0-9]{1,15}$", var.marca))
    error_message = "marca deve ter de 2 a 16 caracteres minúsculos, começando por letra."
  }
}

variable "regiao" {
  description = "Região dos serviços (Cloud Storage e Artifact Registry)."
  type        = string
}

variable "dono" {
  description = "Valor do rótulo dono."
  type        = string
}

variable "implantadores" {
  description = "Membros IAM que implantam Jobs com a SA de ingestão da marca (ex.: a sa-cicd-apply)."
  type        = list(string)
  default     = []
}

variable "leitores_imagens" {
  description = "Membros IAM de fora do projeto que leem as imagens da marca (ex.: a sa-cicd-apply de prd, que copia as imagens de hml)."
  type        = list(string)
  default     = []
}

# --- Bucket landing --------------------------------------------------------------
# Os valores padrão são os da plataforma. Os opcionais abaixo existem para
# importar recursos que a marca já tinha, sem alterá-los.

variable "landing_soft_delete_dias" {
  description = "Retenção de soft delete do bucket landing, em dias."
  type        = number
  default     = 7
}

variable "landing_rotulos" {
  description = "Rótulos do bucket landing. null = rótulos padrão da plataforma."
  type        = map(string)
  default     = null
}

variable "landing_versionamento" {
  description = "Versionamento de objetos no bucket landing."
  type        = bool
  default     = false
}

variable "landing_apagar_versoes_antigas_dias" {
  description = "Apaga as versões substituídas depois de N dias (só com versionamento). null = sem regra."
  type        = number
  default     = null
}

variable "landing_conceder_acesso" {
  description = "Concede roles/storage.objectUser à SA de ingestão no bucket. false quando a SA já tem acesso concedido fora do Terraform."
  type        = bool
  default     = true
}

# --- Service account ----------------------------------------------------------------

variable "sa_nome_exibicao" {
  description = "Nome de exibição da SA de ingestão. null = \"Ingestão <marca>\"."
  type        = string
  default     = null
}

variable "sa_descricao" {
  description = "Descrição da SA de ingestão. null = descrição padrão da plataforma."
  type        = string
  default     = null
}
