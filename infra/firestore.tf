resource "google_firestore_database" "default" {
  project                           = var.project_id
  name                              = "(default)"
  location_id                       = var.region
  type                              = "FIRESTORE_NATIVE"
  delete_protection_state           = "DELETE_PROTECTION_ENABLED"
  point_in_time_recovery_enablement = "POINT_IN_TIME_RECOVERY_DISABLED"

  depends_on = [google_project_service.required]
}

# 記事本文 JSON はサイズ上限・不要なインデックス書き込みコストを避けるため単一フィールドインデックスから除外する。
resource "google_firestore_field" "articles_article_json" {
  project    = var.project_id
  database   = google_firestore_database.default.name
  collection = "articles"
  field      = "articleJson"

  index_config {}
}

# 記事一覧クエリ（orderBy baseDate DESC, seq ASC）用の複合インデックス。
resource "google_firestore_index" "articles_base_date_seq" {
  project    = var.project_id
  database   = google_firestore_database.default.name
  collection = "articles"

  fields {
    field_path = "baseDate"
    order      = "DESCENDING"
  }

  fields {
    field_path = "seq"
    order      = "ASCENDING"
  }
}
