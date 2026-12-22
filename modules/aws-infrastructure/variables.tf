variable "name" {
  description = "Name used for the VPC and EKS cluster."
  type        = string
}

variable "availability_zones" {
  description = "Availability zones for the public and private subnets."
  type        = list(string)

  validation {
    condition     = length(var.availability_zones) >= 2
    error_message = "Provide at least two availability zones."
  }
}

variable "network" {
  description = "VPC address ranges and NAT gateway count. Provide one public and one private subnet per availability zone."
  type = object({
    vpc_cidr           = string
    public_subnets     = list(string)
    private_subnets    = list(string)
    single_nat_gateway = bool
  })

  validation {
    condition     = length(var.network.public_subnets) == length(var.availability_zones) && length(var.network.private_subnets) == length(var.availability_zones)
    error_message = "Provide one public and one private subnet for each availability zone."
  }
}

variable "kubernetes_version" {
  description = "Supported EKS Kubernetes version."
  type        = string
}

variable "node_groups" {
  description = "EKS managed node groups. Set instance types, size limits, disk size, labels, and taints per group."
  type = map(object({
    instance_types = list(string)
    min_size       = number
    max_size       = number
    desired_size   = number
    disk_size      = number
    subnet_indices = optional(list(number))
    labels         = optional(map(string), {})
    taints = optional(list(object({
      key    = string
      value  = string
      effect = string
    })), [])
    tags = optional(map(string), {})
  }))

  validation {
    condition = length(var.node_groups) > 0 && alltrue([
      for group in values(var.node_groups) :
      length(group.instance_types) > 0 && group.min_size >= 0 && group.max_size >= 1 &&
      group.desired_size >= group.min_size && group.desired_size <= group.max_size && group.disk_size >= 20
    ])
    error_message = "Provide at least one node group; each needs an instance type, valid min/desired/max sizes, and at least 20 GiB disk."
  }

  validation {
    condition = alltrue([
      for group in values(var.node_groups) : group.subnet_indices == null ? true :
      length(group.subnet_indices) > 0 && alltrue([
        for index in group.subnet_indices : index >= 0 && index < length(var.availability_zones) && floor(index) == index
      ])
    ])
    error_message = "node_groups subnet_indices must refer to existing private subnets by zero-based index."
  }
}

variable "node_ami_type" {
  description = "AMI type for the EKS managed node groups."
  type        = string
  default     = "AL2023_x86_64_STANDARD"
}

variable "cluster_endpoint_public_access_cidrs" {
  description = "Specific public IPv4 CIDR ranges allowed to reach the EKS Kubernetes API endpoint."
  type        = list(string)

  validation {
    condition = length(var.cluster_endpoint_public_access_cidrs) > 0 && alltrue([
      for cidr in var.cluster_endpoint_public_access_cidrs :
      can(cidrhost(cidr, 0)) && cidr != "0.0.0.0/0" && cidr != "::/0"
    ])
    error_message = "Provide at least one valid, specific public access CIDR; 0.0.0.0/0 is not allowed."
  }
}

variable "s3_bucket_name" {
  description = "Globally unique name for the Parseable S3 bucket."
  type        = string
}

variable "parseable_namespace" {
  description = "Kubernetes namespace of the Parseable service account allowed to use S3."
  type        = string
  default     = "parseable"
}

variable "parseable_service_account_name" {
  description = "Name of the Parseable service account allowed to use S3."
  type        = string
  default     = "parseable"
}

variable "tags" {
  description = "Tags for AWS resources."
  type        = map(string)
  default     = {}
}
