variable "name" {
  description = "Name of the EKS cluster and its AWS resources."
  type        = string
  default     = "parseable-eks"

  validation {
    condition     = can(regex("^[a-z0-9-]{1,32}$", var.name))
    error_message = "name must be 1 to 32 lowercase letters, numbers, or hyphens."
  }
}

variable "kubernetes_version" {
  description = "EKS Kubernetes version. Change this when upgrading the cluster."
  type        = string
  default     = "1.36"
}

variable "vpc_cidr" {
  description = "CIDR range for the new EKS VPC."
  type        = string
  default     = "10.44.0.0/16"

  validation {
    condition     = can(cidrhost(var.vpc_cidr, 0))
    error_message = "vpc_cidr must be a valid CIDR range."
  }
}

variable "availability_zone_count" {
  description = "Number of availability zones for this one EKS cluster."
  type        = number
  default     = 2

  validation {
    condition     = contains([2, 3], var.availability_zone_count)
    error_message = "availability_zone_count must be 2 or 3."
  }
}

variable "endpoint_public_access_cidrs" {
  description = "Public IP CIDR ranges allowed to reach the EKS Kubernetes API."
  type        = list(string)
  default     = ["0.0.0.0/0"]

  validation {
    condition     = length(var.endpoint_public_access_cidrs) > 0 && alltrue([for cidr in var.endpoint_public_access_cidrs : can(cidrhost(cidr, 0))])
    error_message = "endpoint_public_access_cidrs must contain at least one valid CIDR range."
  }
}

variable "node" {
  description = "Managed worker node size, initial count, and root disk size in GiB."
  type = object({
    instance_type = optional(string, "m7i.large")
    count         = optional(number, 2)
    disk_size     = optional(number, 50)
  })
  default  = {}
  nullable = false

  validation {
    condition     = var.node.count >= 1 && floor(var.node.count) == var.node.count
    error_message = "node.count must be a positive whole number."
  }

  validation {
    condition     = var.node.disk_size >= 20 && floor(var.node.disk_size) == var.node.disk_size
    error_message = "node.disk_size must be a whole number of at least 20 GiB."
  }
}

variable "s3_bucket_name" {
  description = "Optional name for the new S3 bucket. Leave unset for an AWS-generated suffix."
  type        = string
  default     = null

  validation {
    condition     = var.s3_bucket_name == null ? true : trimspace(var.s3_bucket_name) != ""
    error_message = "s3_bucket_name must not be empty when set."
  }
}

variable "namespace" {
  description = "Kubernetes namespace for the Parseable service account."
  type        = string
  default     = "parseable"
}

variable "service_account_name" {
  description = "Parseable service account name used for S3 access through IRSA."
  type        = string
  default     = "parseable"
}
