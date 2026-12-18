variable "kubeconfig_path" {
  type    = string
  default = "~/.kube/config"
}

variable "kube_context" {
  type    = string
  default = null
}

variable "parseable_username" {
  type = string
}

variable "parseable_password" {
  type      = string
  sensitive = true
}

variable "cluster_secret" {
  type      = string
  sensitive = true
}

variable "s3_url" {
  type = string
}

variable "s3_bucket" {
  type = string
}

variable "s3_region" {
  type = string
}

variable "s3_access_key" {
  type      = string
  sensitive = true
}

variable "s3_secret_key" {
  type      = string
  sensitive = true
}

variable "storage_class" {
  type = string

  validation {
    condition     = trimspace(var.storage_class) != ""
    error_message = "storage_class must name an existing Kubernetes StorageClass."
  }
}
