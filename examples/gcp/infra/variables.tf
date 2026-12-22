variable "project_id" {
  description = "Google Cloud project ID."
  type        = string
}

variable "region" {
  description = "Google Cloud region for GKE and Cloud Storage."
  type        = string
}

variable "zone" {
  description = "GKE cluster zone within the selected region."
  type        = string
}

variable "name" {
  description = "GKE cluster name and resource prefix."
  type        = string
}

variable "kubernetes_version" {
  description = "Optional minimum GKE version."
  type        = string
  default     = null
}

variable "network" {
  description = "Nonoverlapping node, Pod, Service, and control-plane CIDRs."
  type = object({
    nodes_cidr    = string
    pods_cidr     = string
    services_cidr = string
    master_cidr   = string
  })
}

variable "master_authorized_cidrs" {
  description = "Public CIDRs allowed to reach the GKE API."
  type        = list(string)
}

variable "node_groups" {
  description = "Ingestor and query worker pool sizes."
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
}

variable "bucket_name" {
  description = "Globally unique Parseable Cloud Storage bucket name."
  type        = string
}

variable "labels" {
  description = "Google Cloud resource labels."
  type        = map(string)
  default     = {}
}
