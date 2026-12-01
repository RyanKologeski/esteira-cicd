terraform {
  required_version = ">= 1.9"

  required_providers {
    google = {
      source  = "hashicorp/google"
      version = ">= 6.0, < 8.0"
    }
  }

  # Configuração parcial: bucket e prefixo vêm no `terraform init -backend-config=...`
  # (um prefixo por ambiente: hml/, prd/).
  backend "gcs" {}
}

provider "google" {
  project = var.project_id
  region  = var.region
}
