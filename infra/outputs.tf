output "rss_web_uri" {
  description = "Cloud Run サービス rss-web のアクセス URL"
  value       = google_cloud_run_v2_service.rss_web.uri
}

output "rss_crawl_job_name" {
  description = "Cloud Run ジョブ rss-crawl のリソース名"
  value       = google_cloud_run_v2_job.rss_crawl.name
}

output "artifact_registry_repository_url" {
  description = "Artifact Registry Docker リポジトリの URL"
  value       = "${var.region}-docker.pkg.dev/${var.project_id}/${google_artifact_registry_repository.rss.repository_id}"
}

output "service_account_emails" {
  description = "作成した各サービスアカウントのメールアドレス"
  value = {
    rss_web       = google_service_account.rss_web.email
    rss_crawl     = google_service_account.rss_crawl.email
    rss_scheduler = google_service_account.rss_scheduler.email
  }
}
