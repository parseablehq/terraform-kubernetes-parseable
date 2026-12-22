variable "subscription_id" {
  description = "Azure subscription ID for this deployment."
  type        = string
}

variable "location" {
  description = "Azure region for AKS and Blob storage."
  type        = string
}

variable "name" {
  description = "AKS cluster name and resource prefix."
  type        = string
}

variable "kubernetes_version" {
  description = "Optional supported AKS Kubernetes version."
  type        = string
  default     = null
}

variable "network" {
  description = "VNet and node subnet CIDRs."
  type = object({
    vnet_cidr   = string
    subnet_cidr = string
  })
}

variable "api_server_authorized_ip_ranges" {
  description = "Public IP CIDRs allowed to reach the AKS API."
  type        = list(string)
}

variable "node_groups" {
  description = "Query/system and ingestor worker pool sizes."
  type = object({
    query = object({
      vm_size   = string
      count     = number
      disk_size = number
    })
    ingestor = object({
      vm_size   = string
      count     = number
      disk_size = number
    })
  })
}

variable "storage_account_name" {
  description = "Globally unique Azure Storage account name."
  type        = string
}

variable "container_name" {
  description = "Parseable Blob container name."
  type        = string
  default     = "parseable"
}

variable "tags" {
  description = "Azure resource tags."
  type        = map(string)
  default     = {}
}
