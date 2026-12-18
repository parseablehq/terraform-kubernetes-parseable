output "namespace" {
  description = "Kubernetes namespace where Parseable is deployed."
  value       = module.parseable.namespace
}

output "release_name" {
  description = "Helm release name."
  value       = module.parseable.release_name
}

output "http_endpoint" {
  description = "In-cluster HTTP endpoint."
  value       = module.parseable.http_endpoint
}

output "port_forward_command" {
  description = "Command to access Parseable at http://localhost:8000."
  value       = module.parseable.port_forward_command
}

output "status" {
  description = "Helm release status."
  value       = module.parseable.status
}
