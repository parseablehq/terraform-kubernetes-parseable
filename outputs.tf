locals {
  # Match the chart's default parseable.fullname helper.
  chart_fullname = trim(substr(strcontains(var.release_name, "parseable") ? var.release_name : "${var.release_name}-parseable", 0, 63), "-")
  service_role   = var.deployment_mode == "standalone" ? "standalone" : local.enterprise ? "prism" : "querier"
  service_name   = "${local.chart_fullname}-${local.service_role}-service"
}

output "release_name" {
  description = "Helm release name."
  value       = helm_release.parseable.name
}

output "namespace" {
  description = "Kubernetes namespace where Parseable is deployed."
  value       = var.namespace
}

output "http_endpoint" {
  description = "In-cluster HTTP endpoint using the chart's default Service name and port."
  value       = "http://${local.service_name}.${var.namespace}.svc.cluster.local:80"
}

output "port_forward_command" {
  description = "Command to access Parseable at http://localhost:8000."
  value       = "kubectl port-forward -n ${var.namespace} svc/${local.service_name} 8000:80"
}

output "status" {
  description = "Helm release status."
  value       = helm_release.parseable.status
}

output "env_secret_name" {
  description = "Name of the environment Secret used by Parseable."
  value       = local.env_secret_name
}

output "cluster_name" {
  description = "EKS cluster name when this module creates AWS infrastructure."
  value       = var.create_aws_infrastructure ? module.aws_infrastructure[0].cluster_name : null
}

output "aws_region" {
  description = "AWS region when this module creates AWS infrastructure."
  value       = var.create_aws_infrastructure ? module.aws_infrastructure[0].aws_region : null
}

output "s3_bucket_name" {
  description = "S3 bucket name when this module creates AWS infrastructure."
  value       = var.create_aws_infrastructure ? module.aws_infrastructure[0].s3_bucket_name : null
}
