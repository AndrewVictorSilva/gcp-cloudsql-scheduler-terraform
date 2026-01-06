terraform {
  required_version = ">= 1.0"

  required_providers {
    google = {
      source  = "hashicorp/google"
      version = "~> 5.0"
    }
    archive = {
      source  = "hashicorp/archive"
      version = "~> 2.4"
    }
  }
}

provider "google" {
  project = var.project_id
  region  = var.region
}

# Get project data
data "google_project" "project" {
  project_id = var.project_id
}

# Enable required APIs
resource "google_project_service" "required_apis" {
  for_each = toset([
    "cloudfunctions.googleapis.com",
    "cloudscheduler.googleapis.com",
    "pubsub.googleapis.com",
    "sqladmin.googleapis.com",
    "cloudbuild.googleapis.com",
    "run.googleapis.com",
    "iam.googleapis.com"
  ])

  project            = var.project_id
  service            = each.value
  disable_on_destroy = false
}

# Create Pub/Sub topic
resource "google_pubsub_topic" "instance_mgmt" {
  project = var.project_id
  name    = "InstanceMgmt-tf"

  depends_on = [google_project_service.required_apis]
}

# Service account for Cloud Function runtime
resource "google_service_account" "cloudsql_scheduler" {
  project      = var.project_id
  account_id   = "cloudsql-scheduler-tf"
  display_name = "Cloud SQL Scheduler Service Account (Terraform)"

  depends_on = [google_project_service.required_apis]
}

# Grant Cloud SQL Admin role to service account
resource "google_project_iam_member" "cloudsql_admin" {
  project = var.project_id
  role    = "roles/cloudsql.admin"
  member  = "serviceAccount:${google_service_account.cloudsql_scheduler.email}"

  depends_on = [google_service_account.cloudsql_scheduler]
}

# Create ZIP archive of function source code
data "archive_file" "function_source" {
  type        = "zip"
  output_path = "${path.module}/function-source.zip"

  source {
    content  = file("${path.module}/function/main.py")
    filename = "main.py"
  }

  source {
    content  = file("${path.module}/function/requirements.txt")
    filename = "requirements.txt"
  }
}

# Create GCS bucket for function source code
resource "google_storage_bucket" "function_bucket" {
  project  = var.project_id
  name     = "${var.project_id}-cloudsql-scheduler-functions"
  location = var.region

  uniform_bucket_level_access = true
  force_destroy               = true

  depends_on = [google_project_service.required_apis]
}

# Upload function source to GCS
resource "google_storage_bucket_object" "function_source" {
  name   = "function-source-${data.archive_file.function_source.output_md5}.zip"
  bucket = google_storage_bucket.function_bucket.name
  source = data.archive_file.function_source.output_path
}

# Deploy Cloud Function (Gen2)
resource "google_cloudfunctions2_function" "scheduler_function" {
  project  = var.project_id
  name     = "cloudsql-scheduler-tf"
  location = var.region

  build_config {
    runtime     = "python312"
    entry_point = "process_pubsub"

    source {
      storage_source {
        bucket = google_storage_bucket.function_bucket.name
        object = google_storage_bucket_object.function_source.name
      }
    }
  }

  service_config {
    max_instance_count    = 1
    available_memory      = "256M"
    timeout_seconds       = 540
    service_account_email = google_service_account.cloudsql_scheduler.email

    environment_variables = {
      LOG_EXECUTION_ID = "true"
    }
  }

  event_trigger {
    trigger_region = var.region
    event_type     = "google.cloud.pubsub.topic.v1.messagePublished"
    pubsub_topic   = google_pubsub_topic.instance_mgmt.id
    retry_policy   = "RETRY_POLICY_RETRY"
  }

  depends_on = [
    google_project_service.required_apis,
    google_project_iam_member.cloudsql_admin,
    google_storage_bucket_object.function_source
  ]
}

# Grant Pub/Sub service account permission to invoke function
resource "google_cloud_run_service_iam_member" "pubsub_invoker" {
  project  = var.project_id
  location = google_cloudfunctions2_function.scheduler_function.location
  service  = google_cloudfunctions2_function.scheduler_function.name
  role     = "roles/run.invoker"
  member   = "serviceAccount:service-${data.google_project.project.number}@gcp-sa-pubsub.iam.gserviceaccount.com"

  depends_on = [google_cloudfunctions2_function.scheduler_function]
}

# Cloud Scheduler job - START instance
resource "google_cloud_scheduler_job" "start_instance" {
  project          = var.project_id
  name             = "cloudsql-start-tf"
  description      = "Start Cloud SQL instance at scheduled time (Terraform)"
  schedule         = var.start_schedule
  time_zone        = var.timezone
  attempt_deadline = "320s"
  region           = var.region

  pubsub_target {
    topic_name = google_pubsub_topic.instance_mgmt.id
    data = base64encode(jsonencode({
      instance = var.instance_name
      project  = var.project_id
      action   = "start"
    }))
  }

  depends_on = [
    google_project_service.required_apis,
    google_cloudfunctions2_function.scheduler_function,
    google_cloud_run_service_iam_member.pubsub_invoker
  ]
}

# Cloud Scheduler job - STOP instance
resource "google_cloud_scheduler_job" "stop_instance" {
  project          = var.project_id
  name             = "cloudsql-stop-tf"
  description      = "Stop Cloud SQL instance at scheduled time (Terraform)"
  schedule         = var.stop_schedule
  time_zone        = var.timezone
  attempt_deadline = "320s"
  region           = var.region

  pubsub_target {
    topic_name = google_pubsub_topic.instance_mgmt.id
    data = base64encode(jsonencode({
      instance = var.instance_name
      project  = var.project_id
      action   = "stop"
    }))
  }

  depends_on = [
    google_project_service.required_apis,
    google_cloudfunctions2_function.scheduler_function,
    google_cloud_run_service_iam_member.pubsub_invoker
  ]
}
