terraform {
  required_providers {
    google = {
      source  = "hashicorp/google"
      version = "~> 6.0"
    }
  }
}

variable "project_id" {
  type = string
}

variable "network_id" {
  type        = string
  description = "Cloud SQL を接続する VPC ネットワークの ID"
}

variable "region" {
  type    = string
  default = "asia-northeast1"
}

# アプリ用のサービスアカウント
resource "google_service_account" "app" {
  project      = var.project_id
  account_id   = "ca-desk-app"
  display_name = "CA Desk application"
}

# 修正1: 基本ロールではなく、必要な権限だけを持つ事前定義ロールを付与する
resource "google_project_iam_member" "app_cloudsql_client" {
  project = var.project_id
  role    = "roles/cloudsql.client"
  member  = "serviceAccount:${google_service_account.app.email}"
}

# 修正2: サービスアカウントキーは発行しない（認証の方法は第3回で扱います）

# 修正3: バケットを公開せず、公開防止とバケットレベルアクセスを有効にする
resource "google_storage_bucket" "attachments" {
  project  = var.project_id
  name     = "${var.project_id}-attachments"
  location = var.region

  uniform_bucket_level_access = true
  public_access_prevention    = "enforced"
}

# 修正4: Cloud SQL は公開 IP を持たず、VPC 内からの暗号化接続だけを許可する
resource "google_sql_database_instance" "main" {
  project          = var.project_id
  name             = "ca-desk-db"
  region           = var.region
  database_version = "POSTGRES_16"

  settings {
    tier = "db-custom-1-3840"

    ip_configuration {
      ipv4_enabled    = false
      private_network = var.network_id
      ssl_mode        = "ENCRYPTED_ONLY"
    }
  }
}

# 修正5: Cloud Run は allUsers に開放せず、入口をロードバランサー経由に絞る
resource "google_cloud_run_v2_service" "app" {
  project  = var.project_id
  name     = "ca-desk"
  location = var.region
  ingress  = "INGRESS_TRAFFIC_INTERNAL_LOAD_BALANCER"

  template {
    service_account = google_service_account.app.email
    containers {
      image = "${var.region}-docker.pkg.dev/${var.project_id}/ca-desk/app:latest"
    }
  }
}
