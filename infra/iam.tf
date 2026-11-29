data "google_project" "current" {
  project_id = var.project_id

  depends_on = [google_project_service.required]
}

resource "google_service_account" "rss_web" {
  project      = var.project_id
  account_id   = "rss-web"
  display_name = "RSS Reader Web Service"

  depends_on = [google_project_service.required]
}

resource "google_service_account" "rss_crawl" {
  project      = var.project_id
  account_id   = "rss-crawl"
  display_name = "RSS Reader Crawler Job"

  depends_on = [google_project_service.required]
}

resource "google_service_account" "rss_scheduler" {
  project      = var.project_id
  account_id   = "rss-scheduler"
  display_name = "RSS Reader Cloud Scheduler"

  depends_on = [google_project_service.required]
}

resource "google_project_iam_member" "rss_web_datastore_user" {
  project = var.project_id
  role    = "roles/datastore.user"
  member  = "serviceAccount:${google_service_account.rss_web.email}"
}

resource "google_project_iam_member" "rss_crawl_datastore_user" {
  project = var.project_id
  role    = "roles/datastore.user"
  member  = "serviceAccount:${google_service_account.rss_crawl.email}"
}
