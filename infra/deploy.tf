# GitHub Actions（.github/workflows/deploy.yml）から Cloud Run へデプロイするための設定。
# サービスアカウント鍵は作らず、Workload Identity Federation で GitHub の OIDC トークンを短期の認証情報に交換する。

# デプロイ専用のサービスアカウント（1 パイプラインに 1 サービスアカウント）。
resource "google_service_account" "rss_deployer" {
  project      = var.project_id
  account_id   = "rss-deployer"
  display_name = "RSS Reader GitHub Actions Deployer"

  depends_on = [google_project_service.required]
}

# プール ID は削除後 30 日間は同じ ID で作り直せないため、変更する場合は注意する。
resource "google_iam_workload_identity_pool" "github" {
  project                   = var.project_id
  workload_identity_pool_id = "github-actions"
  display_name              = "GitHub Actions"
  description               = "GitHub Actions からのデプロイ用"

  depends_on = [google_project_service.required]
}

# このリポジトリの main ブランチで動くワークフローのトークンだけを受け付ける。
# main 以外のブランチや別リポジトリのワークフローは、トークン交換の時点で拒否される。
resource "google_iam_workload_identity_pool_provider" "github" {
  project                            = var.project_id
  workload_identity_pool_id          = google_iam_workload_identity_pool.github.workload_identity_pool_id
  workload_identity_pool_provider_id = "dart-rss-reader"
  display_name                       = "dart-rss-reader (main)"

  attribute_mapping = {
    "google.subject"       = "assertion.sub"
    "attribute.repository" = "assertion.repository"
    "attribute.ref"        = "assertion.ref"
  }

  attribute_condition = "assertion.repository == \"${var.github_repository}\" && assertion.ref == \"refs/heads/main\""

  oidc {
    issuer_uri = "https://token.actions.githubusercontent.com"
  }
}

# このリポジトリのワークフローに rss-deployer の権限借用を許可する（main への限定はプロバイダの条件で行う）。
resource "google_service_account_iam_member" "rss_deployer_workload_identity_user" {
  service_account_id = google_service_account.rss_deployer.name
  role               = "roles/iam.workloadIdentityUser"
  member             = "principalSet://iam.googleapis.com/${google_iam_workload_identity_pool.github.name}/attribute.repository/${var.github_repository}"
}

# イメージの push 先は Artifact Registry の rss リポジトリだけに限定する。
resource "google_artifact_registry_repository_iam_member" "rss_deployer_writer" {
  project    = var.project_id
  location   = google_artifact_registry_repository.rss.location
  repository = google_artifact_registry_repository.rss.name
  role       = "roles/artifactregistry.writer"
  member     = "serviceAccount:${google_service_account.rss_deployer.email}"
}

# Cloud Run 開発者ロールはプロジェクト全体ではなく rss-web と rss-crawl にだけ付与する。
# roles/run.developer は *.setIamPolicy を含まない。
resource "google_cloud_run_v2_service_iam_member" "rss_deployer_web_developer" {
  project  = var.project_id
  location = var.region
  name     = google_cloud_run_v2_service.rss_web.name
  role     = "roles/run.developer"
  member   = "serviceAccount:${google_service_account.rss_deployer.email}"
}

resource "google_cloud_run_v2_job_iam_member" "rss_deployer_crawl_developer" {
  project  = var.project_id
  location = var.region
  name     = google_cloud_run_v2_job.rss_crawl.name
  role     = "roles/run.developer"
  member   = "serviceAccount:${google_service_account.rss_deployer.email}"
}

# 新しいリビジョン・ジョブを各実行用サービスアカウントで動かすための actAs 権限。
resource "google_service_account_iam_member" "rss_deployer_act_as_web" {
  service_account_id = google_service_account.rss_web.name
  role               = "roles/iam.serviceAccountUser"
  member             = "serviceAccount:${google_service_account.rss_deployer.email}"
}

resource "google_service_account_iam_member" "rss_deployer_act_as_crawl" {
  service_account_id = google_service_account.rss_crawl.name
  role               = "roles/iam.serviceAccountUser"
  member             = "serviceAccount:${google_service_account.rss_deployer.email}"
}
