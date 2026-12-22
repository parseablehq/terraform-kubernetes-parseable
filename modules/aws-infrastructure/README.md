# AWS infrastructure for Parseable

This module creates the AWS infrastructure for Parseable:

- A VPC with public and private subnets in two availability zones, plus internet and NAT gateways. Workers run in private subnets.
- An EKS cluster, the worker groups you specify, and EBS CSI support for persistent volumes.
- A private S3 data bucket and an IAM role for Parseable's Kubernetes ServiceAccount.

It does not install Parseable.

## Usage

This is the infrastructure module call. The complete `infra/` and `app/` files are below.

```hcl
module "aws_infrastructure" {
  source  = "parseablehq/parseable/kubernetes//modules/aws-infrastructure"
  version = "~> 0.1.0"

  name                                 = var.name
  availability_zones                   = var.availability_zones
  network                              = var.network
  kubernetes_version                   = var.kubernetes_version
  node_groups                          = var.node_groups
  cluster_endpoint_public_access_cidrs = var.cluster_endpoint_public_access_cidrs
  s3_bucket_name                       = var.s3_bucket_name
}
```

## Complete setup

Use Terraform 1.11 or later and AWS credentials allowed to create these resources. For local use, check the active identity with `aws sts get-caller-identity`. Save these three files in an `infra/` directory. Change your region, bucket name, allowed API IP, network, and worker sizes in `terraform.tfvars`. The sample creates one ingestor worker and one query worker.

Save as `infra/main.tf`:

```hcl
terraform {
  required_version = ">= 1.11.0"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = ">= 6.59.0, < 7.0"
    }
  }
}

provider "aws" {
  region = var.region
}

module "aws_infrastructure" {
  source  = "parseablehq/parseable/kubernetes//modules/aws-infrastructure"
  version = "~> 0.1.0"

  name                                 = var.name
  availability_zones                   = var.availability_zones
  network                              = var.network
  kubernetes_version                   = var.kubernetes_version
  node_groups                          = var.node_groups
  node_ami_type                        = var.node_ami_type
  cluster_endpoint_public_access_cidrs = var.cluster_endpoint_public_access_cidrs
  s3_bucket_name                       = var.s3_bucket_name
  parseable_namespace                  = var.parseable_namespace
  parseable_service_account_name       = var.parseable_service_account_name
  tags                                 = var.tags
}

output "cluster_name" {
  description = "EKS cluster name for the Parseable deployment."
  value       = module.aws_infrastructure.cluster_name
}

output "s3_bucket_name" {
  description = "S3 bucket for Parseable data."
  value       = module.aws_infrastructure.s3_bucket_name
}

output "region" {
  description = "AWS region for the Parseable installation."
  value       = var.region
}

output "s3_iam_role_arn" {
  description = "IAM role for the Parseable Kubernetes service account."
  value       = module.aws_infrastructure.s3_iam_role_arn
}
```

Save as `infra/variables.tf`:

```hcl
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

variable "parseable_namespace" {
  description = "Namespace of the Parseable service account used for S3 access."
  type        = string
  default     = "parseable"
}

variable "parseable_service_account_name" {
  description = "Name of the Parseable service account used for S3 access."
  type        = string
  default     = "parseable"
}
```

Save as `infra/terraform.tfvars`:

```hcl
region             = "ap-south-1"
name               = "parseable-eks"
kubernetes_version = "1.35" # Choose a version supported in your region.
s3_bucket_name     = "REPLACE_WITH_GLOBALLY_UNIQUE_BUCKET_NAME"

# Choose available zones in your AWS account and one subnet CIDR per zone.
availability_zones = ["ap-south-1a", "ap-south-1b"]
network = {
  vpc_cidr           = "10.44.0.0/16"
  public_subnets     = ["10.44.1.0/24", "10.44.2.0/24"]
  private_subnets    = ["10.44.11.0/24", "10.44.12.0/24"]
  single_nat_gateway = true
}

# One worker for ingestor; another for querier, Prism, and system pods.
node_groups = {
  ingestor = {
    instance_types = ["t3.large"]
    min_size       = 1
    max_size       = 1
    desired_size   = 1
    disk_size      = 50 # GiB per worker node
    labels         = { role = "ingestor" }
  }
  query = {
    instance_types = ["t3.large"]
    min_size       = 1
    max_size       = 1
    desired_size   = 1
    disk_size      = 50 # GiB per worker node
    labels         = { role = "query" }
  }
}

node_ami_type = "AL2023_x86_64_STANDARD"
# Get your public IP with: curl https://checkip.amazonaws.com
cluster_endpoint_public_access_cidrs = ["REPLACE_WITH_YOUR_PUBLIC_IP/32"]

tags = {
  Project   = "parseable"
  ManagedBy = "terraform"
}

# Change these only if the app uses a different namespace or service account.
parseable_namespace            = "parseable"
parseable_service_account_name = "parseable"
```

`cluster_endpoint_public_access_cidrs` controls the EKS Kubernetes API, not Parseable's UI. Get your current public IP with `curl https://checkip.amazonaws.com` and add `/32`. Keep `parseable_namespace` and `parseable_service_account_name` the same as the app configuration.

## Install Parseable

Apply `infra/main.tf` first:

```bash
terraform -chdir=infra init
terraform -chdir=infra plan
terraform -chdir=infra apply
```

Save as `app/main.tf`. Change deployment settings in `app/terraform.tfvars`; cluster and storage connections are wired below the Parseable module. Keep `app/` next to `infra/` so the state path works. It reads the cluster and storage outputs from the infrastructure state and installs Enterprise Parseable with one public HTTP load balancer for testing. The AWS CLI supplies the EKS login token.

```hcl
module "parseable" {
  source  = "parseablehq/parseable/kubernetes"
  version = "~> 0.1.0"

  namespace             = var.namespace
  release_name          = var.release_name
  chart_version         = var.chart_version
  deployment_mode       = "distributed"
  store_type            = "s3-store"
  traefik               = var.traefik
  traefik_allowed_cidrs = var.traefik_allowed_cidrs

  image = var.image

  parseable_env = {
    username         = var.parseable_username
    password         = var.parseable_password
    "cluster.secret" = var.cluster_secret
    "s3.url"         = "https://s3.${local.region}.amazonaws.com"
    "s3.bucket"      = local.s3_bucket_name
    "s3.region"      = local.region
  }

  parseable_env_revision = var.parseable_env_revision

  replica_count = var.replica_count

  resources = var.resources

  persistence = var.persistence

  node_selectors = var.node_selectors

  service_account = {
    create = true
    name   = var.service_account_name
    annotations = {
      "eks.amazonaws.com/role-arn" = local.s3_iam_role_arn
    }
  }

  depends_on = [kubernetes_storage_class_v1.gp3]
}

terraform {
  required_version = ">= 1.11.0"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = ">= 6.59.0, < 7.0"
    }
    helm = {
      source  = "hashicorp/helm"
      version = ">= 3.0.0, < 4.0.0"
    }
    kubernetes = {
      source  = "hashicorp/kubernetes"
      version = ">= 3.2.1, < 4.0.0"
    }
  }
}

data "terraform_remote_state" "infra" {
  backend = "local"

  config = {
    path = "${path.module}/../infra/terraform.tfstate"
  }
}

locals {
  region          = data.terraform_remote_state.infra.outputs.region
  cluster_name    = data.terraform_remote_state.infra.outputs.cluster_name
  s3_bucket_name  = data.terraform_remote_state.infra.outputs.s3_bucket_name
  s3_iam_role_arn = data.terraform_remote_state.infra.outputs.s3_iam_role_arn
}

provider "aws" {
  region = local.region
}

data "aws_eks_cluster" "parseable" {
  name = local.cluster_name
}

provider "helm" {
  kubernetes = {
    host                   = data.aws_eks_cluster.parseable.endpoint
    cluster_ca_certificate = base64decode(data.aws_eks_cluster.parseable.certificate_authority[0].data)
    exec = {
      api_version = "client.authentication.k8s.io/v1beta1"
      command     = "aws"
      args        = ["eks", "get-token", "--region", local.region, "--cluster-name", local.cluster_name]
    }
  }
}

provider "kubernetes" {
  host                   = data.aws_eks_cluster.parseable.endpoint
  cluster_ca_certificate = base64decode(data.aws_eks_cluster.parseable.certificate_authority[0].data)

  exec {
    api_version = "client.authentication.k8s.io/v1beta1"
    command     = "aws"
    args        = ["eks", "get-token", "--region", local.region, "--cluster-name", local.cluster_name]
  }
}

resource "kubernetes_storage_class_v1" "gp3" {
  metadata { name = var.storage_class_name }

  storage_provisioner    = "ebs.csi.aws.com"
  volume_binding_mode    = "WaitForFirstConsumer"
  allow_volume_expansion = true

  parameters = { type = "gp3", encrypted = "true" }
}

output "namespace" {
  description = "Kubernetes namespace where Parseable is deployed."
  value       = module.parseable.namespace
}

output "load_balancer_service" {
  description = "Traefik Service exposing Prism and ingestor through one public LoadBalancer."
  value       = module.parseable.traefik_service
}

output "prism_endpoint" {
  description = "Public HTTP endpoint for the Prism UI on port 8000."
  value       = module.parseable.public_http_endpoint
}

output "ingestor_endpoint" {
  description = "Public HTTP endpoint for ingestion on port 8001."
  value       = module.parseable.public_ingestor_endpoint
}

output "status" {
  description = "Helm release status."
  value       = module.parseable.status
}
```

Save as `app/variables.tf`:

```hcl
variable "namespace" {
  description = "Kubernetes namespace for Parseable."
  type        = string
}

variable "release_name" {
  description = "Parseable Helm release name."
  type        = string
}

variable "chart_version" {
  description = "Parseable Helm chart version."
  type        = string
}

variable "traefik" {
  description = "Install the public Traefik load balancer used by this example."
  type        = bool
}

variable "image" {
  description = "Parseable Enterprise image settings."
  type        = any
}

variable "replica_count" {
  description = "Number of ingestor, querier, and Prism pods."
  type        = map(number)
}

variable "resources" {
  description = "CPU and memory requests and limits by component."
  type        = any
}

variable "persistence" {
  description = "Persistent volume settings by component."
  type        = any
}

variable "node_selectors" {
  description = "Worker node labels used to place Parseable components."
  type        = map(map(string))
}

variable "storage_class_name" {
  description = "Name of the gp3 StorageClass created for Parseable volumes."
  type        = string
}

variable "service_account_name" {
  description = "Parseable service account name; match the infrastructure configuration."
  type        = string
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
  description = "Stable shared secret for distributed Parseable."
  type        = string
  sensitive   = true
}

variable "traefik_allowed_cidrs" {
  description = "Public IP ranges allowed to reach Parseable through Traefik. Use your public IP with /32."
  type        = list(string)

  validation {
    condition     = length(var.traefik_allowed_cidrs) > 0 && alltrue([for cidr in var.traefik_allowed_cidrs : can(cidrhost(cidr, 0))])
    error_message = "Set traefik_allowed_cidrs to at least one valid CIDR, such as 203.0.113.10/32."
  }
}

variable "parseable_env_revision" {
  description = "Set to 2 for the first credential change, then increase for each later change. Omit on first install."
  type        = number
  default     = null
}
```

Save these values as `app/terraform.tfvars`, replace the placeholders, and keep the file out of Git. Restrict access to Terraform state because it contains credentials:

```hcl
namespace     = "parseable"
release_name  = "parseable"
chart_version = "3.2.8"
traefik       = true
image = {
  enterprise = true
  tag        = "v3.2.8"
}

replica_count = {
  ingestor = 2
  querier  = 1
  prism    = 1
}

resources = {
  ingestor = {
    requests = { cpu = "250m", memory = "512Mi" }
    limits   = { cpu = "1", memory = "2Gi" }
  }
  querier = {
    requests = { cpu = "250m", memory = "512Mi" }
    limits   = { cpu = "1", memory = "2Gi" }
  }
  prism = {
    requests = { cpu = "250m", memory = "512Mi" }
    limits   = { cpu = "1", memory = "2Gi" }
  }
}

node_selectors = {
  ingestor = { role = "ingestor" }
  querier  = { role = "query" }
  prism    = { role = "query" }
}

# Keep all storageClass values equal to storage_class_name.
storage_class_name   = "parseable-gp3"
service_account_name = "parseable"
persistence = {
  ingestor = { staging = { enabled = true, size = "5Gi", storageClass = "parseable-gp3" } }
  querier  = { hotTier = { enabled = true, size = "15Gi", storageClass = "parseable-gp3" } }
  prism = {
    persistence = { enabled = false }
    cache       = { enabled = true, size = "5Gi", storageClass = "parseable-gp3" }
  }
}

parseable_username = "admin"
parseable_password = "REPLACE_WITH_A_STRONG_PASSWORD"

# Generate once with: openssl rand -hex 8
cluster_secret = "REPLACE_WITH_A_STABLE_CLUSTER_SECRET"

# Find your public IP with: curl https://checkip.amazonaws.com
traefik_allowed_cidrs = ["REPLACE_WITH_YOUR_PUBLIC_IP/32"]

# When changing credentials after installation, set 2; increase for later changes.
# parseable_env_revision = 2
```

Run the app from its own directory:

```bash
terraform -chdir=app init
terraform -chdir=app plan
terraform -chdir=app apply
terraform -chdir=app output
```

If infrastructure state uses a remote backend, change `data.terraform_remote_state.infra` in `app/main.tf` to use the same backend and state location. To remove everything, destroy `app/` first, then `infra/`.

<!-- BEGIN_TF_DOCS -->
## Requirements

| Name | Version |
| ---- | ------- |
| <a name="requirement_terraform"></a> [terraform](#requirement\_terraform) | >= 1.11.0 |
| <a name="requirement_aws"></a> [aws](#requirement\_aws) | >= 6.59.0, < 7.0 |

## Providers

| Name | Version |
| ---- | ------- |
| <a name="provider_aws"></a> [aws](#provider\_aws) | >= 6.59.0, < 7.0 |

## Modules

| Name | Source | Version |
| ---- | ------ | ------- |
| <a name="module_ebs_csi_driver_irsa"></a> [ebs\_csi\_driver\_irsa](#module\_ebs\_csi\_driver\_irsa) | terraform-aws-modules/iam/aws//modules/iam-role-for-service-accounts | ~> 6.0 |
| <a name="module_eks"></a> [eks](#module\_eks) | terraform-aws-modules/eks/aws | ~> 21.0 |
| <a name="module_parseable_s3_irsa"></a> [parseable\_s3\_irsa](#module\_parseable\_s3\_irsa) | terraform-aws-modules/iam/aws//modules/iam-role-for-service-accounts | ~> 6.0 |
| <a name="module_vpc"></a> [vpc](#module\_vpc) | terraform-aws-modules/vpc/aws | ~> 5.0 |

## Resources

| Name | Type |
| ---- | ---- |
| [aws_iam_policy.parseable_s3](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/iam_policy) | resource |
| [aws_s3_bucket.parseable](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/s3_bucket) | resource |
| [aws_s3_bucket_public_access_block.parseable](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/s3_bucket_public_access_block) | resource |
| [aws_s3_bucket_server_side_encryption_configuration.parseable](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/s3_bucket_server_side_encryption_configuration) | resource |
| [aws_iam_policy_document.parseable_s3](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/data-sources/iam_policy_document) | data source |

## Inputs

| Name | Description | Type | Default | Required |
| ---- | ----------- | ---- | ------- | :------: |
| <a name="input_availability_zones"></a> [availability\_zones](#input\_availability\_zones) | Availability zones for the public and private subnets. | `list(string)` | n/a | yes |
| <a name="input_cluster_endpoint_public_access_cidrs"></a> [cluster\_endpoint\_public\_access\_cidrs](#input\_cluster\_endpoint\_public\_access\_cidrs) | Specific public IPv4 CIDR ranges allowed to reach the EKS Kubernetes API endpoint. | `list(string)` | n/a | yes |
| <a name="input_kubernetes_version"></a> [kubernetes\_version](#input\_kubernetes\_version) | Supported EKS Kubernetes version. | `string` | n/a | yes |
| <a name="input_name"></a> [name](#input\_name) | Name used for the VPC and EKS cluster. | `string` | n/a | yes |
| <a name="input_network"></a> [network](#input\_network) | VPC address ranges and NAT gateway count. Provide one public and one private subnet per availability zone. | <pre>object({<br/>    vpc_cidr           = string<br/>    public_subnets     = list(string)<br/>    private_subnets    = list(string)<br/>    single_nat_gateway = bool<br/>  })</pre> | n/a | yes |
| <a name="input_node_ami_type"></a> [node\_ami\_type](#input\_node\_ami\_type) | AMI type for the EKS managed node groups. | `string` | `"AL2023_x86_64_STANDARD"` | no |
| <a name="input_node_groups"></a> [node\_groups](#input\_node\_groups) | EKS managed node groups. Set instance types, size limits, disk size, labels, and taints per group. | <pre>map(object({<br/>    instance_types = list(string)<br/>    min_size       = number<br/>    max_size       = number<br/>    desired_size   = number<br/>    disk_size      = number<br/>    subnet_indices = optional(list(number))<br/>    labels         = optional(map(string), {})<br/>    taints = optional(list(object({<br/>      key    = string<br/>      value  = string<br/>      effect = string<br/>    })), [])<br/>    tags = optional(map(string), {})<br/>  }))</pre> | n/a | yes |
| <a name="input_parseable_namespace"></a> [parseable\_namespace](#input\_parseable\_namespace) | Kubernetes namespace of the Parseable service account allowed to use S3. | `string` | `"parseable"` | no |
| <a name="input_parseable_service_account_name"></a> [parseable\_service\_account\_name](#input\_parseable\_service\_account\_name) | Name of the Parseable service account allowed to use S3. | `string` | `"parseable"` | no |
| <a name="input_s3_bucket_name"></a> [s3\_bucket\_name](#input\_s3\_bucket\_name) | Globally unique name for the Parseable S3 bucket. | `string` | n/a | yes |
| <a name="input_tags"></a> [tags](#input\_tags) | Tags for AWS resources. | `map(string)` | `{}` | no |

## Outputs

| Name | Description |
| ---- | ----------- |
| <a name="output_cluster_endpoint"></a> [cluster\_endpoint](#output\_cluster\_endpoint) | Kubernetes API endpoint of the EKS cluster. |
| <a name="output_cluster_name"></a> [cluster\_name](#output\_cluster\_name) | Name of the created EKS cluster. |
| <a name="output_s3_bucket_name"></a> [s3\_bucket\_name](#output\_s3\_bucket\_name) | Name of the Parseable data bucket. |
| <a name="output_s3_iam_role_arn"></a> [s3\_iam\_role\_arn](#output\_s3\_iam\_role\_arn) | IAM role ARN for the Parseable Kubernetes service account. |
| <a name="output_vpc_id"></a> [vpc\_id](#output\_vpc\_id) | ID of the created VPC. |
<!-- END_TF_DOCS -->

## License

This repository is licensed under the [GNU Affero General Public License v3.0](../../LICENSE).
