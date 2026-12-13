variable "project_id" {
  description = "リソースを作成する Google Cloud プロジェクト ID"
  type        = string

  validation {
    condition     = length(trimspace(var.project_id)) > 0
    error_message = "project_id は空でない文字列を指定してください。"
  }
}

variable "region" {
  description = "全リソースを配置する Google Cloud リージョン（無料枠に収めるため us-central1 固定）"
  type        = string
  default     = "us-central1"

  validation {
    condition     = var.region == "us-central1"
    error_message = "region は us-central1 のみ指定できます。"
  }
}

variable "billing_account_id" {
  description = "予算アラートを設定する Cloud Billing アカウント ID（例: 012345-6789AB-CDEF01）"
  type        = string

  validation {
    condition     = can(regex("^[0-9A-Za-z-]+$", var.billing_account_id))
    error_message = "billing_account_id は英数字とハイフンで指定してください。"
  }
}

variable "iap_allowed_member" {
  description = "Cloud Run サービス rss-web への IAP アクセスを許可する IAM メンバー（例: user:you@example.com）"
  type        = string

  validation {
    condition     = can(regex("^(user|group|serviceAccount|domain):.+$", var.iap_allowed_member))
    error_message = "iap_allowed_member は 'user:...' 等の IAM メンバー形式で指定してください。"
  }
}

variable "alert_email" {
  description = "ジョブ失敗アラートおよび予算アラートの通知先メールアドレス"
  type        = string

  validation {
    condition     = can(regex("^[^@\\s]+@[^@\\s]+\\.[^@\\s]+$", var.alert_email))
    error_message = "alert_email は有効なメールアドレス形式で指定してください。"
  }
}

variable "feed_urls" {
  description = "rss-crawl が巡回するフィード URL（カンマ区切り）"
  type        = string

  validation {
    condition     = length(trimspace(var.feed_urls)) > 0
    error_message = "feed_urls は空でない文字列を指定してください。"
  }
}

variable "container_image" {
  description = "rss-web と rss-crawl が使用するコンテナイメージ URI（初回適用後は GitHub Actions が更新し Terraform では差分無視）"
  type        = string
  default     = "us-docker.pkg.dev/cloudrun/container/hello"

  validation {
    condition     = length(trimspace(var.container_image)) > 0
    error_message = "container_image は空でない文字列を指定してください。"
  }
}

variable "artifact_registry_cleanup_dry_run" {
  description = "Artifact Registry クリーンアップポリシーのドライラン有効化（初回は true で確認し、問題なければ false に切り替え）"
  type        = bool
  default     = true
}

variable "budget_currency_code" {
  description = "月額予算アラートの通貨コード（ISO 4217 3文字大文字。請求先アカウントの通貨コードと一致させる必要があります）"
  type        = string
  default     = "JPY"

  validation {
    condition     = can(regex("^[A-Z]{3}$", var.budget_currency_code))
    error_message = "budget_currency_code は JPY や USD など ISO 4217 の3文字大文字で指定してください。"
  }
}

variable "budget_amount" {
  description = "月額予算アラートのしきい値（整数。既定は JPY 150。USD 建てアカウントの場合は budget_currency_code = \"USD\"、budget_amount = 1 などを指定）"
  type        = number
  default     = 150

  validation {
    condition     = var.budget_amount >= 1 && floor(var.budget_amount) == var.budget_amount
    error_message = "budget_amount は 1 以上の整数を指定してください。"
  }
}

variable "github_repository" {
  description = "Cloud Run へのデプロイを許可する GitHub リポジトリ（owner/name 形式）。このリポジトリの main ブランチのワークフローだけがデプロイできる"
  type        = string
  default     = "tminasen/dart-rss-reader"

  validation {
    condition     = can(regex("^[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+$", var.github_repository))
    error_message = "github_repository は owner/name 形式で指定してください。"
  }
}
