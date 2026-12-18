variable "kubeconfig_path" {
  description = "Path to the kubeconfig file."
  type        = string
  default     = "~/.kube/config"
}

variable "kube_context" {
  description = "Kubeconfig context to use. Defaults to the kubeconfig's current context."
  type        = string
  default     = null
}

variable "parseable_username" {
  description = "Parseable administrator username."
  type        = string
  sensitive   = true
}

variable "parseable_password" {
  description = "Parseable administrator password."
  type        = string
  sensitive   = true
}

variable "storage_class" {
  description = "StorageClass for the standalone data and staging volumes."
  type        = string

  validation {
    condition     = trimspace(var.storage_class) != ""
    error_message = "storage_class must name an existing Kubernetes StorageClass."
  }
}
