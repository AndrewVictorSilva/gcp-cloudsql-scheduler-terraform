output "function_name" {
  description = "Name of the deployed Cloud Function"
  value       = google_cloudfunctions2_function.scheduler_function.name
}

output "function_url" {
  description = "URL of the Cloud Function"
  value       = google_cloudfunctions2_function.scheduler_function.service_config[0].uri
}

output "pubsub_topic" {
  description = "Pub/Sub topic name"
  value       = google_pubsub_topic.instance_mgmt.name
}

output "service_account_email" {
  description = "Service account email for the function"
  value       = google_service_account.cloudsql_scheduler.email
}

output "start_job_name" {
  description = "Cloud Scheduler START job name"
  value       = google_cloud_scheduler_job.start_instance.name
}

output "stop_job_name" {
  description = "Cloud Scheduler STOP job name"
  value       = google_cloud_scheduler_job.stop_instance.name
}

output "test_start_command" {
  description = "Command to manually trigger START"
  value       = "gcloud pubsub topics publish ${google_pubsub_topic.instance_mgmt.name} --message='{\"instance\": \"${var.instance_name}\", \"project\": \"${var.project_id}\", \"action\": \"start\"}'"
}

output "test_stop_command" {
  description = "Command to manually trigger STOP"
  value       = "gcloud pubsub topics publish ${google_pubsub_topic.instance_mgmt.name} --message='{\"instance\": \"${var.instance_name}\", \"project\": \"${var.project_id}\", \"action\": \"stop\"}'"
}

output "view_logs_command" {
  description = "Command to view function logs"
  value       = "gcloud functions logs read ${google_cloudfunctions2_function.scheduler_function.name} --region=${var.region} --limit=50"
}
