terraform {
  required_version = "~> 1.17"

  required_providers {
    google = {
      source  = "hashicorp/google"
      version = "~> 8.9"
    }
  }

  # Bucket criado fora do Terraform (bootstrap), com versionamento.
  backend "gcs" {
    bucket = "esteira-cicd-prd-tfstate"
    prefix = "envs/prd"
  }
}
