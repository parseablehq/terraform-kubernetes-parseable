output "namespace" {
  description = "Kubernetes namespace where Parseable is deployed."
  value       = module.parseable.namespace
}

output "load_balancer_service" {
  description = "Traefik Service exposing Prism and ingestor through one public LoadBalancer."
  value       = module.parseable.traefik_service
}

output "prism_endpoint" {
  description = "Public HTTP endpoint for Prism on port 8000."
  value       = module.parseable.public_http_endpoint
}

output "ingestor_endpoint" {
  description = "Public HTTP endpoint for ingestion on port 8001."
  value       = module.parseable.public_ingestor_endpoint
}

output "status" {
  description = "Parseable Helm release status."
  value       = module.parseable.status
}
