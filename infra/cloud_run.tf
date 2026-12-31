resource "google_cloud_run_v2_service" "rss_web" {
  project      = var.project_id
  name         = "rss-web"
  location     = var.region
  ingress      = "INGRESS_TRAFFIC_ALL"
  launch_stage = "BETA"
  iap_enabled  = true

  template {
    service_account = google_service_account.rss_web.email

    scaling {
      min_instance_count = 0
      max_instance_count = 2
    }

    containers {
      image = var.container_image

      ports {
        container_port = 8080
      }

      resources {
        cpu_idle          = true
        startup_cpu_boost = true
      }

      env {
        name  = "CRAWL_MODE"
        value = "off"
      }

      env {
        name  = "REPOSITORY"
        value = "firestore"
      }

      env {
        name  = "GOOGLE_CLOUD_PROJECT"
        value = var.project_id
      }

      startup_probe {
        http_get {
          path = "/healthz"
        }
      }
    }
  }

  # イメージは GitHub Actions（gcloud）が更新する。gcloud は client / client_version も書き換えるため差分から除外する。
  lifecycle {
    ignore_changes = [
      client,
      client_version,
      template[0].containers[0].image,
    ]
  }

  depends_on = [
    google_project_service.required,
    google_firestore_database.default,
  ]
}

resource "google_iap_web_cloud_run_service_iam_member" "rss_web_iap_accessor" {
  project                = var.project_id
  location               = var.region
  cloud_run_service_name = google_cloud_run_v2_service.rss_web.name
  role                   = "roles/iap.httpsResourceAccessor"
  member                 = var.iap_allowed_member

  depends_on = [google_project_service.required]
}

# Cloud Run 直接 IAP 構成では、IAP サービスエージェントが認証後にバックエンドを起動するため roles/run.invoker が必要。
resource "google_cloud_run_v2_service_iam_member" "iap_run_invoker" {
  project  = var.project_id
  location = var.region
  name     = google_cloud_run_v2_service.rss_web.name
  role     = "roles/run.invoker"
  member   = "serviceAccount:service-${data.google_project.current.number}@gcp-sa-iap.iam.gserviceaccount.com"

  depends_on = [google_project_service.required]
}

resource "google_cloud_run_v2_job" "rss_crawl" {
  project  = var.project_id
  name     = "rss-crawl"
  location = var.region

  template {
    template {
      max_retries     = 1
      timeout         = "300s"
      service_account = google_service_account.rss_crawl.email

      containers {
        image   = var.container_image
        command = ["/app/bin/crawl"]

        env {
          name  = "REPOSITORY"
          value = "firestore"
        }

        env {
          name  = "FEED_URLS"
          value = var.feed_urls
        }

        env {
          name  = "GOOGLE_CLOUD_PROJECT"
          value = var.project_id
        }
      }
    }
  }

  # イメージは GitHub Actions（gcloud）が更新する。gcloud は client / client_version も書き換えるため差分から除外する。
  lifecycle {
    ignore_changes = [
      client,
      client_version,
      template[0].template[0].containers[0].image,
    ]
  }

  depends_on = [
    google_project_service.required,
    google_firestore_database.default,
  ]
}

resource "google_cloud_run_v2_job_iam_member" "scheduler_run_invoker" {
  project  = var.project_id
  location = var.region
  name     = google_cloud_run_v2_job.rss_crawl.name
  role     = "roles/run.invoker"
  member   = "serviceAccount:${google_service_account.rss_scheduler.email}"

  depends_on = [google_project_service.required]
}
