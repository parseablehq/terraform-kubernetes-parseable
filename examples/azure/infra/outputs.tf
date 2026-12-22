output "subscription_id" {
  description = "Azure subscription used for this deployment."
  value       = var.subscription_id
}

output "cluster_name" {
  description = "Name of the AKS cluster."
  value       = module.azure_infrastructure.cluster_name
}

output "resource_group_name" {
  description = "Resource group containing AKS."
  value       = module.azure_infrastructure.resource_group_name
}

output "storage_account_name" {
  description = "Parseable Blob storage account."
  value       = module.azure_infrastructure.storage_account_name
}

output "storage_container_name" {
  description = "Parseable Blob container."
  value       = module.azure_infrastructure.storage_container_name
}

output "storage_access_key" {
  description = "Sensitive Blob access key used by the current Parseable chart."
  value       = module.azure_infrastructure.storage_access_key
  sensitive   = true
}
