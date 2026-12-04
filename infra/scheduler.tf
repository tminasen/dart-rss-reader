resource "google_cloud_scheduler_job" "rss_crawl" {
  project     = var.project_id
  name        = "rss-crawl"
  description = "30 分ごとに Cloud Run ジョブ rss-crawl を実行する"
  region      = var.region
  schedule    = "*/30 * * * *"
  time_zone   = "Asia/Tokyo"

  http_target {
    http_method = "POST"
    uri         = "https://${var.region}-run.googleapis.com/apis/run.googleapis.com/v1/namespaces/${var.project_id}/jobs/${google_cloud_run_v2_job.rss_crawl.name}:run"

    oauth_token {
      service_account_email = google_service_account.rss_scheduler.email
      scope                 = "https://www.googleapis.com/auth/cloud-platform"
    }
  }

  depends_on = [
    google_project_service.required,
    google_cloud_run_v2_job_iam_member.scheduler_run_invoker,
  ]
}
