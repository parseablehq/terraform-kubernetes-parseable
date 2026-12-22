variable "name" {
  description = "Name of the AKS cluster and prefix for its resources."
  type        = string
}

variable "location" {
  description = "Azure region for AKS and Blob storage."
  type        = string
}

variable "kubernetes_version" {
  description = "Optional supported AKS Kubernetes version; omit for the region's default."
  type        = string
  default     = null
}

variable "network" {
  description = "VNet and node subnet address ranges."
  type = object({
    vnet_cidr   = string
    subnet_cidr = string
  })
}

variable "api_server_authorized_ip_ranges" {
  description = "Public CIDRs allowed to reach the AKS Kubernetes API."
  type        = list(string)

  validation {
    condition = length(var.api_server_authorized_ip_ranges) > 0 && alltrue([
      for cidr in var.api_server_authorized_ip_ranges : can(cidrhost(cidr, 0)) && cidr != "0.0.0.0/0"
    ])
    error_message = "Provide specific API access CIDRs; 0.0.0.0/0 is not allowed."
  }
}

variable "node_groups" {
  description = "Query/system and ingestor AKS worker pools."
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

  validation {
    condition = alltrue([
      for group in [var.node_groups.query, var.node_groups.ingestor] : group.count >= 1 && group.disk_size >= 30
    ])
    error_message = "Each node group needs at least one node and a 30 GiB OS disk."
  }
}

variable "storage_account_name" {
  description = "Globally unique, lowercase Azure Storage account name (3-24 letters or digits)."
  type        = string

  validation {
    condition     = can(regex("^[a-z0-9]{3,24}$", var.storage_account_name))
    error_message = "storage_account_name must be 3-24 lowercase letters or digits."
  }
}

variable "container_name" {
  description = "Blob container for Parseable data."
  type        = string
  default     = "parseable"
}

variable "tags" {
  description = "Azure resource tags."
  type        = map(string)
  default     = {}
}
