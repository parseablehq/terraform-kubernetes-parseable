variable "project_id" {
  description = "Google Cloud project where GKE and Cloud Storage are created."
  type        = string
}

variable "region" {
  description = "Google Cloud region for GKE and Cloud Storage."
  type        = string
}

variable "zone" {
  description = "GKE cluster zone. A zonal cluster makes each node count an actual node count."
  type        = string
}

variable "name" {
  description = "Name of the GKE cluster and prefix for its resources."
  type        = string
}

variable "kubernetes_version" {
  description = "Optional minimum GKE version; omit for the release channel default."
  type        = string
  default     = null
}

variable "network" {
  description = "Nonoverlapping subnet, Pod, Service, and control-plane CIDRs."
  type = object({
    nodes_cidr    = string
    pods_cidr     = string
    services_cidr = string
    master_cidr   = string
  })
}

variable "master_authorized_cidrs" {
  description = "Public CIDRs allowed to reach the GKE Kubernetes API."
  type        = list(string)

  validation {
    condition = length(var.master_authorized_cidrs) > 0 && alltrue([
      for cidr in var.master_authorized_cidrs : can(cidrhost(cidr, 0)) && cidr != "0.0.0.0/0"
    ])
    error_message = "Provide specific API access CIDRs; 0.0.0.0/0 is not allowed."
  }
}

variable "node_groups" {
  description = "GKE ingestor and query worker pools."
  type = object({
    ingestor = object({
      machine_type = string
      count        = number
      disk_size    = number
    })
    query = object({
      machine_type = string
      count        = number
      disk_size    = number
    })
  })

  validation {
    condition = alltrue([
      for group in [var.node_groups.ingestor, var.node_groups.query] : group.count >= 1 && group.disk_size >= 30
    ])
    error_message = "Each node group needs at least one node and a 30 GiB boot disk."
  }
}

variable "bucket_name" {
  description = "Globally unique Google Cloud Storage bucket name."
  type        = string
}

variable "labels" {
  description = "Google Cloud resource labels."
  type        = map(string)
  default     = {}
}
