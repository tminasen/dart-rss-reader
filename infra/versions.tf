terraform {
  # HashiCorp の CI 侵害（HCSEC-2026-64、2026-12-05 検知）を受け、2026-12-05 より前に
  # リリースされたバージョンに完全固定する。上げるときは .terraform.lock.hcl と
  # .terraform-version も同じ PR で更新し、差分をレビューしてから入れる。
  required_version = "= 1.17.3"

  required_providers {
    google = {
      source  = "hashicorp/google"
      version = "= 8.12.0"
    }
  }

  # バケット名等は環境固有値のため `terraform init -backend-config=...` で渡す。
  backend "gcs" {}
}

provider "google" {
  project = var.project_id
  region  = var.region
}
