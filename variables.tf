variable "project_id" {
  description = "GCP Project ID"
  type        = string
}

variable "region" {
  description = "GCP region for resources"
  type        = string
  default     = "southamerica-east1"
}

variable "instance_name" {
  description = "Name of the Cloud SQL instance to schedule"
  type        = string
}

variable "timezone" {
  description = "Timezone for scheduler jobs"
  type        = string
  default     = "America/Sao_Paulo"
}

variable "start_schedule" {
  description = "Cron schedule for starting instance (default: 8 AM Mon-Fri)"
  type        = string
  default     = "0 8 * * 1-5"
}

variable "stop_schedule" {
  description = "Cron schedule for stopping instance (default: 6 PM Mon-Fri)"
  type        = string
  default     = "0 18 * * 1-5"
}
