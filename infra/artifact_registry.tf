resource "google_artifact_registry_repository" "rss" {
  project                = var.project_id
  location               = var.region
  repository_id          = "rss"
  description            = "Docker repository for dart-rss-reader"
  format                 = "DOCKER"
  cleanup_policy_dry_run = var.artifact_registry_cleanup_dry_run

  # DELETE と KEEP を併用する仕様上、KEEP が優先され直近 3 世代のみ保持される。
  cleanup_policies {
    id     = "delete-older-versions"
    action = "DELETE"

    condition {
      tag_state  = "ANY"
      older_than = "0s"
    }
  }

  cleanup_policies {
    id     = "keep-recent-versions"
    action = "KEEP"

    most_recent_versions {
      keep_count = 3
    }
  }

  depends_on = [google_project_service.required]
}
