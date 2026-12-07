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

# NG例1: 基本ロール（Editor）を付与している
resource "google_project_iam_member" "app_editor" {
  project = var.project_id
  role    = "roles/editor"
  member  = "serviceAccount:${google_service_account.app.email}"
}

# NG例2: サービスアカウントキー（鍵ファイル）を発行している
resource "google_service_account_key" "app" {
  service_account_id = google_service_account.app.name
}

# NG例3: 添付ファイル用バケットを全世界に公開している
resource "google_storage_bucket" "attachments" {
  project  = var.project_id
  name     = "${var.project_id}-attachments"
  location = var.region
}

resource "google_storage_bucket_iam_member" "attachments_public" {
  bucket = google_storage_bucket.attachments.name
  role   = "roles/storage.objectViewer"
  member = "allUsers"
}

# NG例4: Cloud SQL に公開 IP を付けている
resource "google_sql_database_instance" "main" {
  project          = var.project_id
  name             = "ca-desk-db"
  region           = var.region
  database_version = "POSTGRES_16"

  settings {
    tier = "db-custom-1-3840"

    ip_configuration {
      ipv4_enabled = true
      authorized_networks {
        name  = "everywhere"
        value = "0.0.0.0/0"
      }
    }
  }
}

# NG例5: Cloud Run を誰でも呼び出せる状態にしている
resource "google_cloud_run_v2_service" "app" {
  project  = var.project_id
  name     = "ca-desk"
  location = var.region

  template {
    service_account = google_service_account.app.email
    containers {
      image = "${var.region}-docker.pkg.dev/${var.project_id}/ca-desk/app:latest"
    }
  }
}

resource "google_cloud_run_v2_service_iam_member" "public" {
  project  = var.project_id
  location = var.region
  name     = google_cloud_run_v2_service.app.name
  role     = "roles/run.invoker"
  member   = "allUsers"
}
