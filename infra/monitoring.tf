resource "google_monitoring_notification_channel" "email" {
  project      = var.project_id
  display_name = "RSS Reader Alert Email"
  type         = "email"

  labels = {
    email_address = var.alert_email
  }

  depends_on = [google_project_service.required]
}

resource "google_monitoring_alert_policy" "rss_crawl_failed" {
  project      = var.project_id
  display_name = "Cloud Run job rss-crawl failed"
  combiner     = "OR"

  conditions {
    display_name = "rss-crawl execution failed"

    condition_threshold {
      filter = join(" AND ", [
        "resource.type = \"cloud_run_job\"",
        "resource.labels.job_name = \"${google_cloud_run_v2_job.rss_crawl.name}\"",
        "metric.type = \"run.googleapis.com/job/completed_execution_count\"",
        "metric.labels.result = \"failed\"",
      ])

      duration        = "0s"
      comparison      = "COMPARISON_GT"
      threshold_value = 0

      aggregations {
        alignment_period     = "300s"
        per_series_aligner   = "ALIGN_SUM"
        cross_series_reducer = "REDUCE_SUM"
      }

      trigger {
        count = 1
      }
    }
  }

  notification_channels = [
    google_monitoring_notification_channel.email.name,
  ]

  alert_strategy {
    auto_close = "604800s"
  }

  depends_on = [google_project_service.required]
}

# 支出上限（spend cap）は設けず、予算しきい値到達時の通知のみを行う。
resource "google_billing_budget" "monthly" {
  billing_account = var.billing_account_id
  display_name    = "RSS Reader Monthly Budget"

  budget_filter {
    projects = ["projects/${data.google_project.current.number}"]
  }

  amount {
    specified_amount {
      currency_code = var.budget_currency_code
      units         = tostring(var.budget_amount)
    }
  }

  threshold_rules {
    threshold_percent = 0.5
  }

  threshold_rules {
    threshold_percent = 0.9
  }

  threshold_rules {
    threshold_percent = 1.0
  }

  all_updates_rule {
    monitoring_notification_channels = [
      google_monitoring_notification_channel.email.name,
    ]
    disable_default_iam_recipients = true
  }

  depends_on = [google_project_service.required]
}
