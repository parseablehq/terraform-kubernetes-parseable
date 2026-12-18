variable "aws_region" {
  description = "AWS region for the EKS cluster and S3 bucket."
  type        = string
}

variable "kubeconfig_path" {
  description = "Path to kubeconfig after EKS is created."
  type        = string
  default     = "~/.kube/config"
}

variable "parseable_username" {
  description = "Parseable administrator username."
  type        = string
}

variable "parseable_password" {
  description = "Parseable administrator password."
  type        = string
  sensitive   = true
}

variable "cluster_secret" {
  description = "Stable shared secret for distributed Parseable. Generate once with openssl rand -hex 8."
  type        = string
  sensitive   = true
}
