output "cluster_name" {
  description = "EKS cluster name."
  value       = module.parseable.cluster_name
}

output "aws_region" {
  description = "AWS region used by the EKS cluster and S3 bucket."
  value       = module.parseable.aws_region
}

output "s3_bucket_name" {
  description = "Parseable S3 bucket name."
  value       = module.parseable.s3_bucket_name
}

output "prism_endpoint" {
  description = "Public HTTP endpoint for the Enterprise UI. For testing only; no TLS is configured."
  value       = local.prism_lb_address != "" ? "http://${local.prism_lb_address}" : "pending: kubectl get svc -n parseable parseable-prism-service"
}

output "ingestor_endpoint" {
  description = "Public HTTP ingestion endpoint. For testing only; no TLS is configured."
  value       = local.ingestor_lb_address != "" ? "http://${local.ingestor_lb_address}" : "pending: kubectl get svc -n parseable parseable-ingestor-service"
}

output "status" {
  description = "Parseable Helm release status."
  value       = module.parseable.status
}

locals {
  prism_lb_hostname    = try(trimspace(data.kubernetes_service_v1.prism.status[0].load_balancer[0].ingress[0].hostname), "")
  prism_lb_ip          = try(trimspace(data.kubernetes_service_v1.prism.status[0].load_balancer[0].ingress[0].ip), "")
  prism_lb_address     = local.prism_lb_hostname != "" ? local.prism_lb_hostname : local.prism_lb_ip
  ingestor_lb_hostname = try(trimspace(data.kubernetes_service_v1.ingestor.status[0].load_balancer[0].ingress[0].hostname), "")
  ingestor_lb_ip       = try(trimspace(data.kubernetes_service_v1.ingestor.status[0].load_balancer[0].ingress[0].ip), "")
  ingestor_lb_address  = local.ingestor_lb_hostname != "" ? local.ingestor_lb_hostname : local.ingestor_lb_ip
}
