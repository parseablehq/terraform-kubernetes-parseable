variable "aws_region" {
  description = "AWS region for the EKS cluster and S3 bucket."
  type        = string
}

variable "eks_api_access_cidrs" {
  description = "Your public IP address as /32 CIDR, allowed to access the EKS Kubernetes API."
  type        = list(string)

  validation {
    condition     = length(var.eks_api_access_cidrs) > 0 && alltrue([for cidr in var.eks_api_access_cidrs : can(cidrhost(cidr, 0)) && cidr != "0.0.0.0/0"])
    error_message = "eks_api_access_cidrs must contain your public IP as a CIDR, not 0.0.0.0/0."
  }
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
