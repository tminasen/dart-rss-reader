terraform {
  required_version = ">= 1.5.0"

  required_providers {
    google = {
      source  = "hashicorp/google"
      version = ">= 6.31.0"
    }
  }

  # バケット名等は環境固有値のため `terraform init -backend-config=...` で渡す。
  backend "gcs" {}
}

provider "google" {
  project = var.project_id
  region  = var.region
}
