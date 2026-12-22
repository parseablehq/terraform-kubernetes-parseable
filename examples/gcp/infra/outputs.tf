output "project_id" {
  description = "Google Cloud project ID."
  value       = module.gcp_infrastructure.project_id
}

output "region" {
  description = "Google Cloud region."
  value       = module.gcp_infrastructure.region
}

output "zone" {
  description = "GKE cluster zone."
  value       = module.gcp_infrastructure.zone
}

output "cluster_name" {
  description = "Name of the GKE cluster."
  value       = module.gcp_infrastructure.cluster_name
}

output "bucket_name" {
  description = "Parseable Cloud Storage bucket name."
  value       = module.gcp_infrastructure.bucket_name
}

output "gcs_credentials_json" {
  description = "Sensitive GCS service account JSON required by the current chart."
  value       = module.gcp_infrastructure.gcs_credentials_json
  sensitive   = true
}
