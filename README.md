# Cloud SQL Instance Scheduler

Terraform module to automatically start and stop Google Cloud SQL instances on a schedule, reducing costs for development and staging environments.

## Overview

This solution uses Cloud Scheduler, Pub/Sub, and Cloud Functions to automatically manage Cloud SQL instance states. By running instances only during business hours, you can save up to 69% on compute costs compared to running 24/7.

### Architecture

```
Cloud Scheduler (cron) → Pub/Sub Topic → Cloud Function → Cloud SQL API
```

**Components:**

- **Cloud Scheduler**: Triggers start/stop actions on schedule
- **Pub/Sub Topic**: Message queue for instance management commands
- **Cloud Function (Gen2)**: Python function that calls Cloud SQL Admin API
- **Service Account**: Executes API calls with Cloud SQL Admin permissions

## Features

- Automatic instance start/stop on customizable schedules
- Support for MySQL, PostgreSQL, and SQL Server instances
- Configurable timezone support
- Infrastructure as Code with Terraform
- Minimal infrastructure costs (< $1/month)
- Easy to extend for multiple instances

## Prerequisites

- Google Cloud Platform project with billing enabled
- [Terraform](https://www.terraform.io/downloads) >= 1.0
- [gcloud CLI](https://cloud.google.com/sdk/docs/install) installed and configured
- Appropriate IAM permissions to create resources

## Quick Start

### 1. Clone and Configure

```bash
git clone <your-repo-url>
cd cloudsql-scheduler-terraform

# Copy example configuration
cp terraform.tfvars.example terraform.tfvars
```

### 2. Edit Configuration

Edit `terraform.tfvars` with your values:

```hcl
project_id    = "your-gcp-project-id"
region        = "your-region"
instance_name = "your-cloudsql-instance"
timezone      = "your/timezone"
```

### 3. Authenticate with GCP

```bash
gcloud auth application-default login
gcloud config set project your-gcp-project-id
```

### 4. Deploy Infrastructure

```bash
terraform init
terraform plan
terraform apply
```

Type `yes` when prompted to confirm.

## Configuration

### Variables

| Variable         | Description              | Default           | Required |
| ---------------- | ------------------------ | ----------------- | -------- |
| `project_id`     | GCP Project ID           | -                 | Yes      |
| `region`         | GCP region for resources | `your-gcp-region` | No       |
| `instance_name`  | Cloud SQL instance name  | -                 | Yes      |
| `timezone`       | Timezone for scheduler   | `your/timezone`   | No       |
| `start_schedule` | Cron schedule for start  | `0 8 * * 1-5`     | No       |
| `stop_schedule`  | Cron schedule for stop   | `0 18 * * 1-5`    | No       |

### Schedule Format

Schedules use standard cron syntax: `minute hour day month day-of-week`

Examples:

- `0 8 * * 1-5` - 8:00 AM Monday through Friday
- `0 18 * * 1-5` - 6:00 PM Monday through Friday
- `0 7 * * *` - 7:00 AM every day
- `30 20 * * 1-5` - 8:30 PM Monday through Friday

Use [crontab.guru](https://crontab.guru/) for help with cron expressions.

### Timezone Reference

Common timezone values:

- `America/New_York` - US Eastern
- `America/Los_Angeles` - US Pacific
- `America/Chicago` - US Central
- `America/Sao_Paulo` - Brazil
- `Europe/London` - UK
- `Europe/Paris` - Central Europe
- `Asia/Tokyo` - Japan
- `Australia/Sydney` - Australia

See [IANA timezone database](https://en.wikipedia.org/wiki/List_of_tz_database_time_zones) for complete list.

## Testing

After deployment, test the function manually:

```bash
# Start instance
gcloud pubsub topics publish InstanceMgmt-tf \
    --message='{"instance": "your-instance", "project": "your-project-id", "action": "start"}'

# Stop instance
gcloud pubsub topics publish InstanceMgmt-tf \
    --message='{"instance": "your-instance", "project": "your-project-id", "action": "stop"}'

# Check instance status
gcloud sql instances describe your-instance --format="value(state)"

# View function logs
gcloud functions logs read cloudsql-scheduler-tf \
    --region=your-region \
    --limit=20
```

## Cost Estimation

### Running 24/7 vs Scheduled

| Schedule             | Hours/Week | Cost Savings  |
| -------------------- | ---------- | ------------- |
| 24/7                 | 168 hours  | 0% (baseline) |
| 8 AM - 6 PM, Mon-Fri | 50 hours   | ~70%          |
| 8 AM - 6 PM, Mon-Sat | 60 hours   | ~64%          |
| 9 AM - 5 PM, Mon-Fri | 40 hours   | ~76%          |

### Infrastructure Costs

- Cloud Scheduler: $0.10/month per job (2 jobs = $0.20/month)
- Cloud Functions: ~$0.01/month (minimal invocations)
- Pub/Sub: ~$0.01/month (minimal messages)
- **Total: ~$0.25/month**

Note: Cloud SQL storage costs continue while instance is stopped.

## Managing Multiple Instances

### Option 1: Separate Terraform Workspaces

```bash
# Create workspace for production
terraform workspace new prod
terraform apply -var-file=prod.tfvars

# Create workspace for staging
terraform workspace new staging
terraform apply -var-file=staging.tfvars
```

### Option 2: Module Composition

Create a `main.tf` that uses this as a module:

```hcl
module "postgres_dev" {
  source = "./cloudsql-scheduler-terraform"

  project_id    = "my-project"
  instance_name = "postgres-dev"
  region        = "us-central1"
  start_schedule = "0 8 * * 1-5"
  stop_schedule  = "0 18 * * 1-5"
}

module "mysql_staging" {
  source = "./cloudsql-scheduler-terraform"

  project_id    = "my-project"
  instance_name = "mysql-staging"
  region        = "us-central1"
  start_schedule = "0 9 * * 1-5"
  stop_schedule  = "0 17 * * 1-5"
}
```

### Option 3: Additional Scheduler Jobs

Add more jobs in `main.tf` for additional instances using the same function and topic.

## Maintenance

### Update Schedule

1. Edit schedule in `terraform.tfvars`
2. Run `terraform apply`

### Pause Scheduling

```bash
# Pause jobs
gcloud scheduler jobs pause cloudsql-start-tf --location=your-region
gcloud scheduler jobs pause cloudsql-stop-tf --location=your-region

# Resume jobs
gcloud scheduler jobs resume cloudsql-start-tf --location=your-region
gcloud scheduler jobs resume cloudsql-stop-tf --location=your-region
```

### Update Function Code

1. Modify `function/main.py`
2. Run `terraform apply`

Terraform will detect changes and redeploy the function.

### View Logs

```bash
# Function execution logs
gcloud functions logs read cloudsql-scheduler-tf --region=your-region --limit=50

# Scheduler job status
gcloud scheduler jobs describe cloudsql-start-tf --location=your-region

# All logs in Cloud Logging
gcloud logging read "resource.type=cloud_function AND resource.labels.function_name=cloudsql-scheduler-tf" --limit=50
```

## Troubleshooting

### Issue: API Not Enabled

**Error:** `Error 403: ... API has not been used in project`

**Solution:** Wait 2-3 minutes for APIs to fully enable, then re-run `terraform apply`.

### Issue: Permission Denied

**Error:** `Error 403: Permission denied`

**Solution:** Ensure you have the following IAM roles:

- `roles/iam.serviceAccountAdmin`
- `roles/cloudfunctions.developer`
- `roles/cloudscheduler.admin`
- `roles/pubsub.admin`

Or use `roles/owner` / `roles/editor` for full access.

### Issue: Function Not Triggered

**Check:** Verify Pub/Sub permissions on Cloud Run service:

```bash
gcloud run services get-iam-policy cloudsql-scheduler-tf --region=your-region
```

Should show: `service-PROJECT_NUMBER@gcp-sa-pubsub.iam.gserviceaccount.com` with `roles/run.invoker`

**Fix:** Re-apply the IAM binding:

```bash
terraform apply -replace=google_cloud_run_service_iam_member.pubsub_invoker
```

### Issue: Instance Not Stopping/Starting

**Check:** Function logs for errors:

```bash
gcloud functions logs read cloudsql-scheduler-tf --region=your-region --limit=20
```

**Common causes:**

- Incorrect instance name (check spelling and case)
- Instance in different project
- Service account missing Cloud SQL Admin role

### Issue: Bucket Name Conflict

**Error:** `Error 409: Bucket already exists`

**Solution:** Change bucket name in `main.tf`:

```hcl
resource "google_storage_bucket" "function_bucket" {
  name = "${var.project_id}-cloudsql-scheduler-v2"  # Add suffix
  ...
}
```

## Cleanup

To remove all resources:

```bash
terraform destroy
```

Type `yes` when prompted.

**Note:** This does not delete your Cloud SQL instance, only the scheduling infrastructure.

## Security Considerations

- Service account follows principle of least privilege (only Cloud SQL Admin role)
- Function is not publicly accessible (authenticated via Pub/Sub service account)
- No sensitive data in Pub/Sub messages (only instance names)
- All API calls logged to Cloud Logging
- Terraform state may contain sensitive data - use remote state with encryption

## Best Practices

### Remote State

For production use, configure remote state backend:

```hcl
# backend.tf
terraform {
  backend "gcs" {
    bucket = "your-terraform-state-bucket"
    prefix = "cloudsql-scheduler"
  }
}
```

### State Security

Add to `.gitignore`:

```
.terraform/
*.tfstate
*.tfstate.*
.terraform.lock.hcl
function-source.zip
```

### Variable Management

Do not commit `terraform.tfvars` with production values. Use:

- Environment variables (`TF_VAR_*`)
- Secret managers (Google Secret Manager, HashiCorp Vault)
- CI/CD pipeline variables

### Module Versioning

Pin module versions for stability:

```hcl
module "cloudsql_scheduler" {
  source = "github.com/your-username/cloudsql-scheduler-terraform?ref=v1.0.0"
  ...
}
```

## Limitations

- Function timeout is 540 seconds (9 minutes) - sufficient for Cloud SQL API calls
- Cloud SQL instances take 2-3 minutes to fully start/stop
- Scheduler precision is ±1 minute (not suitable for exact-time requirements)
- Cannot schedule instance creation/deletion (only start/stop)

## Contributing

Contributions welcome! Please:

1. Fork the repository
2. Create a feature branch
3. Make your changes with clear commit messages
4. Test thoroughly
5. Submit a pull request

## License

MIT License - see LICENSE file for details.

## Support

For issues and questions:

- Open an issue on GitHub
- Check existing issues for solutions
- Review Cloud Functions and Cloud Scheduler documentation

## References

- [Cloud SQL Admin API](https://cloud.google.com/sql/docs/mysql/admin-api)
- [Cloud Functions Documentation](https://cloud.google.com/functions/docs)
- [Cloud Scheduler Documentation](https://cloud.google.com/scheduler/docs)
- [Terraform Google Provider](https://registry.terraform.io/providers/hashicorp/google/latest/docs)

## Changelog

### v1.0.0

- Initial release
- Support for MySQL, PostgreSQL, and SQL Server
- Configurable schedules and timezones
- Terraform infrastructure as code
- Complete documentation
