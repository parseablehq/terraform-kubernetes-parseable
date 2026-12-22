locals {
  # Match the chart's parseable.fullname helper, including naming overrides.
  chart_name     = var.name_override == null || var.name_override == "" ? "parseable" : var.name_override
  chart_fullname = trim(substr(var.fullname_override != null && var.fullname_override != "" ? var.fullname_override : strcontains(var.release_name, local.chart_name) ? var.release_name : "${var.release_name}-${local.chart_name}", 0, 63), "-")
  service_role   = var.deployment_mode == "standalone" ? "standalone" : local.enterprise ? "prism" : "querier"
  service_name   = "${local.chart_fullname}-${local.service_role}-service"
  service_port   = lookup(var.service_ports, local.service_role, 80)
  traefik_address = var.traefik ? try(coalesce(
    try(data.kubernetes_service_v1.traefik[0].status[0].load_balancer[0].ingress[0].hostname, null),
    try(data.kubernetes_service_v1.traefik[0].status[0].load_balancer[0].ingress[0].ip, null)
  ), null) : null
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
  description = "In-cluster HTTP endpoint for the selected Parseable Service."
  value       = "http://${local.service_name}.${var.namespace}.svc.cluster.local:${local.service_port}"
}

output "port_forward_command" {
  description = "Command to access Parseable at http://localhost:8000."
  value       = "kubectl port-forward -n ${var.namespace} svc/${local.service_name} 8000:${local.service_port}"
}

output "status" {
  description = "Helm release status."
  value       = helm_release.parseable.status
}

output "env_secret_name" {
  description = "Name of the environment Secret used by Parseable."
  value       = local.env_secret_name
}

output "traefik_service" {
  description = "Traefik LoadBalancer Service name when enabled."
  value       = var.traefik ? helm_release.traefik[0].name : null
}

output "public_http_endpoint" {
  description = "Public Parseable HTTP endpoint on port 8000 when Traefik has an external address."
  value       = local.traefik_address == null ? null : "http://${local.traefik_address}:8000"
}

output "public_ingestor_endpoint" {
  description = "Public direct ingestion endpoint on port 8001 for distributed mode with Traefik."
  value       = var.deployment_mode != "distributed" || local.traefik_address == null ? null : "http://${local.traefik_address}:8001"
}
