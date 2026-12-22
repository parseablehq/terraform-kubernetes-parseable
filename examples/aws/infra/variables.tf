variable "region" {
  description = "AWS region for the EKS cluster and S3 bucket."
  type        = string
}

variable "name" {
  description = "Name for the EKS cluster and VPC."
  type        = string
}

variable "kubernetes_version" {
  description = "Supported EKS Kubernetes version."
  type        = string
}

variable "availability_zones" {
  description = "Availability zones for the EKS VPC."
  type        = list(string)
}

variable "network" {
  description = "VPC CIDR, subnets, and gateway settings."
  type = object({
    vpc_cidr           = string
    public_subnets     = list(string)
    private_subnets    = list(string)
    single_nat_gateway = bool
  })
}

variable "node_groups" {
  description = "EKS worker groups and their size, disk, labels, and taints."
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
}

variable "node_ami_type" {
  description = "AMI type for EKS managed worker nodes."
  type        = string
  default     = "AL2023_x86_64_STANDARD"
}

variable "cluster_endpoint_public_access_cidrs" {
  description = "Public IP CIDR ranges allowed to reach the EKS Kubernetes API."
  type        = list(string)
}

variable "s3_bucket_name" {
  description = "Globally unique name for the Parseable S3 bucket."
  type        = string
}

variable "tags" {
  description = "Tags to add to the AWS infrastructure."
  type        = map(string)
  default     = {}
}
