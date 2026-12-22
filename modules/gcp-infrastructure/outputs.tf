output "cluster_name" {
  description = "Name of the GKE cluster."
  value       = google_container_cluster.parseable.name
}

output "region" {
  description = "Google Cloud region."
  value       = var.region
}

output "zone" {
  description = "GKE cluster zone."
  value       = var.zone
}

output "project_id" {
  description = "Google Cloud project ID."
  value       = var.project_id
}

output "bucket_name" {
  description = "Cloud Storage bucket used by Parseable."
  value       = google_storage_bucket.parseable.name
}

output "gcs_credentials_json" {
  description = "GCS service account JSON required by the current chart. Protect the infrastructure state."
  value       = base64decode(google_service_account_key.parseable.private_key)
  sensitive   = true
}
