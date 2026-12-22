output "cluster_name" {
  description = "Name of the AKS cluster."
  value       = azurerm_kubernetes_cluster.parseable.name
}

output "resource_group_name" {
  description = "Resource group containing the AKS cluster."
  value       = azurerm_resource_group.parseable.name
}

output "storage_account_name" {
  description = "Azure Blob storage account name."
  value       = azurerm_storage_account.parseable.name
}

output "storage_container_name" {
  description = "Blob container used by Parseable."
  value       = azurerm_storage_container.parseable.name
}

output "storage_access_key" {
  description = "Blob access key used by the current Parseable Helm chart. Protect the infrastructure state."
  value       = azurerm_storage_account.parseable.primary_access_key
  sensitive   = true
}

output "location" {
  description = "Azure region."
  value       = var.location
}
