# Azure infrastructure for Parseable

This module creates the Azure infrastructure for Parseable:

- A resource group, virtual network, and subnet for the workers.
- An AKS cluster with a query/system pool and a separate ingestor pool.
- A Storage Account and private Blob container for Parseable data.

It does not install Parseable.

## Usage

This is the infrastructure module call. The complete `infra/` and `app/` files are below.

```hcl
module "azure_infrastructure" {
  source  = "parseablehq/parseable/kubernetes//modules/azure-infrastructure"
  version = "~> 0.1.0"

  name                            = var.name
  location                        = var.location
  network                         = var.network
  api_server_authorized_ip_ranges = var.api_server_authorized_ip_ranges
  node_groups                     = var.node_groups
  storage_account_name            = var.storage_account_name
}
```

## Complete setup

Use Terraform 1.11 or later and an Azure identity allowed to create these resources. For local use, sign in with `az login` and select the subscription with `az account set --subscription <subscription-id>`. Save these three files in an `infra/` directory. Change the subscription, storage account name, API access IP, region, network, and worker sizes in `terraform.tfvars`. The storage account name must be globally unique and contain 3–24 lowercase letters or digits. The sample creates one ingestor worker and one query worker.

Save as `infra/main.tf`:

```hcl
terraform {
  required_version = ">= 1.11.0"

  required_providers {
    azurerm = {
      source  = "hashicorp/azurerm"
      version = ">= 4.0, < 5.0"
    }
  }
}

provider "azurerm" {
  features {}
  subscription_id = var.subscription_id
}

module "azure_infrastructure" {
  source  = "parseablehq/parseable/kubernetes//modules/azure-infrastructure"
  version = "~> 0.1.0"

  name                            = var.name
  location                        = var.location
  kubernetes_version              = var.kubernetes_version
  network                         = var.network
  api_server_authorized_ip_ranges = var.api_server_authorized_ip_ranges
  node_groups                     = var.node_groups
  storage_account_name            = var.storage_account_name
  container_name                  = var.container_name
  tags                            = var.tags
}

output "subscription_id" {
  description = "Azure subscription used for this deployment."
  value       = var.subscription_id
}

output "cluster_name" {
  description = "Name of the AKS cluster."
  value       = module.azure_infrastructure.cluster_name
}

output "resource_group_name" {
  description = "Resource group containing AKS."
  value       = module.azure_infrastructure.resource_group_name
}

output "storage_account_name" {
  description = "Parseable Blob storage account."
  value       = module.azure_infrastructure.storage_account_name
}

output "storage_container_name" {
  description = "Parseable Blob container."
  value       = module.azure_infrastructure.storage_container_name
}

output "storage_access_key" {
  description = "Sensitive Blob access key used by the current Parseable chart."
  value       = module.azure_infrastructure.storage_access_key
  sensitive   = true
}
```

Save as `infra/variables.tf`:

```hcl
variable "subscription_id" {
  description = "Azure subscription ID for this deployment."
  type        = string
}

variable "location" {
  description = "Azure region for AKS and Blob storage."
  type        = string
}

variable "name" {
  description = "AKS cluster name and resource prefix."
  type        = string
}

variable "kubernetes_version" {
  description = "Optional supported AKS Kubernetes version."
  type        = string
  default     = null
}

variable "network" {
  description = "VNet and node subnet CIDRs."
  type = object({
    vnet_cidr   = string
    subnet_cidr = string
  })
}

variable "api_server_authorized_ip_ranges" {
  description = "Public IP CIDRs allowed to reach the AKS API."
  type        = list(string)
}

variable "node_groups" {
  description = "Query/system and ingestor worker pool sizes."
  type = object({
    query = object({
      vm_size   = string
      count     = number
      disk_size = number
    })
    ingestor = object({
      vm_size   = string
      count     = number
      disk_size = number
    })
  })
}

variable "storage_account_name" {
  description = "Globally unique Azure Storage account name."
  type        = string
}

variable "container_name" {
  description = "Parseable Blob container name."
  type        = string
  default     = "parseable"
}

variable "tags" {
  description = "Azure resource tags."
  type        = map(string)
  default     = {}
}
```

Save as `infra/terraform.tfvars`:

```hcl
subscription_id      = "REPLACE_WITH_AZURE_SUBSCRIPTION_ID"
location             = "centralindia"
name                 = "parseable-aks"
storage_account_name = "REPLACEWITHUNIQUEACCOUNT"
container_name       = "parseable"

# Use the public IP from: curl https://checkip.amazonaws.com
api_server_authorized_ip_ranges = ["REPLACE_WITH_YOUR_PUBLIC_IP/32"]

network = {
  vnet_cidr   = "10.44.0.0/16"
  subnet_cidr = "10.44.1.0/24"
}

# One system/query worker and one ingestor worker. Disk size is GiB per node.
node_groups = {
  query    = { vm_size = "Standard_D2s_v5", count = 1, disk_size = 50 }
  ingestor = { vm_size = "Standard_D2s_v5", count = 1, disk_size = 50 }
}

tags = { Project = "parseable", ManagedBy = "terraform" }
```

`api_server_authorized_ip_ranges` controls the AKS Kubernetes API and Storage Account public IP rules, not Parseable's UI. Get your public IP with `curl https://checkip.amazonaws.com` and add `/32`. Protect Terraform state because it contains the storage access key.

## Install Parseable

Apply `infra/main.tf` first:

```bash
terraform -chdir=infra init
terraform -chdir=infra plan
terraform -chdir=infra apply
```

Save as `app/main.tf`. Change deployment settings in `app/terraform.tfvars`; cluster and storage connections are wired below the Parseable module. Keep `app/` next to `infra/` so the state path works. It reads the cluster and storage outputs from the infrastructure state and installs Enterprise Parseable with one public HTTP load balancer for testing.

```hcl
module "parseable" {
  source  = "parseablehq/parseable/kubernetes"
  version = "~> 0.1.0"

  namespace             = var.namespace
  release_name          = var.release_name
  chart_version         = var.chart_version
  deployment_mode       = "distributed"
  store_type            = "blob-store"
  traefik               = var.traefik
  traefik_allowed_cidrs = var.traefik_allowed_cidrs

  image = var.image

  parseable_env = {
    username         = var.parseable_username
    password         = var.parseable_password
    "cluster.secret" = var.cluster_secret
    "azr.url"        = "https://${local.storage_account_name}.blob.core.windows.net"
    "azr.account"    = local.storage_account_name
    "azr.container"  = local.storage_container_name
    "azr.access_key" = local.storage_access_key
  }

  parseable_env_revision = var.parseable_env_revision

  replica_count = var.replica_count

  resources = var.resources

  persistence = var.persistence

  node_selectors = var.node_selectors
}

terraform {
  required_version = ">= 1.11.0"

  required_providers {
    azurerm = {
      source  = "hashicorp/azurerm"
      version = ">= 4.0, < 5.0"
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
  config  = { path = "${path.module}/../infra/terraform.tfstate" }
}

locals {
  subscription_id        = data.terraform_remote_state.infra.outputs.subscription_id
  cluster_name           = data.terraform_remote_state.infra.outputs.cluster_name
  resource_group_name    = data.terraform_remote_state.infra.outputs.resource_group_name
  storage_account_name   = data.terraform_remote_state.infra.outputs.storage_account_name
  storage_container_name = data.terraform_remote_state.infra.outputs.storage_container_name
  storage_access_key     = data.terraform_remote_state.infra.outputs.storage_access_key
}

provider "azurerm" {
  features {}
  subscription_id = local.subscription_id
}

data "azurerm_kubernetes_cluster" "parseable" {
  name                = local.cluster_name
  resource_group_name = local.resource_group_name
}

provider "helm" {
  kubernetes = {
    host                   = data.azurerm_kubernetes_cluster.parseable.kube_config[0].host
    client_certificate     = base64decode(data.azurerm_kubernetes_cluster.parseable.kube_config[0].client_certificate)
    client_key             = base64decode(data.azurerm_kubernetes_cluster.parseable.kube_config[0].client_key)
    cluster_ca_certificate = base64decode(data.azurerm_kubernetes_cluster.parseable.kube_config[0].cluster_ca_certificate)
  }
}

provider "kubernetes" {
  host                   = data.azurerm_kubernetes_cluster.parseable.kube_config[0].host
  client_certificate     = base64decode(data.azurerm_kubernetes_cluster.parseable.kube_config[0].client_certificate)
  client_key             = base64decode(data.azurerm_kubernetes_cluster.parseable.kube_config[0].client_key)
  cluster_ca_certificate = base64decode(data.azurerm_kubernetes_cluster.parseable.kube_config[0].cluster_ca_certificate)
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
  description = "Public HTTP endpoint for Prism on port 8000."
  value       = module.parseable.public_http_endpoint
}

output "ingestor_endpoint" {
  description = "Public HTTP endpoint for ingestion on port 8001."
  value       = module.parseable.public_ingestor_endpoint
}

output "status" {
  description = "Parseable Helm release status."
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
  ingestor = 1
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

persistence = {
  ingestor = { staging = { enabled = true, size = "5Gi", storageClass = "managed-csi" } }
  querier  = { hotTier = { enabled = true, size = "15Gi", storageClass = "managed-csi" } }
  prism = {
    persistence = { enabled = false }
    cache       = { enabled = true, size = "5Gi", storageClass = "managed-csi" }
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
| <a name="requirement_azurerm"></a> [azurerm](#requirement\_azurerm) | >= 4.0, < 5.0 |

## Providers

| Name | Version |
| ---- | ------- |
| <a name="provider_azurerm"></a> [azurerm](#provider\_azurerm) | >= 4.0, < 5.0 |

## Modules

No modules.

## Resources

| Name | Type |
| ---- | ---- |
| [azurerm_kubernetes_cluster.parseable](https://registry.terraform.io/providers/hashicorp/azurerm/latest/docs/resources/kubernetes_cluster) | resource |
| [azurerm_kubernetes_cluster_node_pool.ingestor](https://registry.terraform.io/providers/hashicorp/azurerm/latest/docs/resources/kubernetes_cluster_node_pool) | resource |
| [azurerm_resource_group.parseable](https://registry.terraform.io/providers/hashicorp/azurerm/latest/docs/resources/resource_group) | resource |
| [azurerm_role_assignment.aks_network](https://registry.terraform.io/providers/hashicorp/azurerm/latest/docs/resources/role_assignment) | resource |
| [azurerm_storage_account.parseable](https://registry.terraform.io/providers/hashicorp/azurerm/latest/docs/resources/storage_account) | resource |
| [azurerm_storage_container.parseable](https://registry.terraform.io/providers/hashicorp/azurerm/latest/docs/resources/storage_container) | resource |
| [azurerm_subnet.nodes](https://registry.terraform.io/providers/hashicorp/azurerm/latest/docs/resources/subnet) | resource |
| [azurerm_user_assigned_identity.aks](https://registry.terraform.io/providers/hashicorp/azurerm/latest/docs/resources/user_assigned_identity) | resource |
| [azurerm_virtual_network.parseable](https://registry.terraform.io/providers/hashicorp/azurerm/latest/docs/resources/virtual_network) | resource |

## Inputs

| Name | Description | Type | Default | Required |
| ---- | ----------- | ---- | ------- | :------: |
| <a name="input_api_server_authorized_ip_ranges"></a> [api\_server\_authorized\_ip\_ranges](#input\_api\_server\_authorized\_ip\_ranges) | Public CIDRs allowed to reach the AKS Kubernetes API. | `list(string)` | n/a | yes |
| <a name="input_container_name"></a> [container\_name](#input\_container\_name) | Blob container for Parseable data. | `string` | `"parseable"` | no |
| <a name="input_kubernetes_version"></a> [kubernetes\_version](#input\_kubernetes\_version) | Optional supported AKS Kubernetes version; omit for the region's default. | `string` | `null` | no |
| <a name="input_location"></a> [location](#input\_location) | Azure region for AKS and Blob storage. | `string` | n/a | yes |
| <a name="input_name"></a> [name](#input\_name) | Name of the AKS cluster and prefix for its resources. | `string` | n/a | yes |
| <a name="input_network"></a> [network](#input\_network) | VNet and node subnet address ranges. | <pre>object({<br/>    vnet_cidr   = string<br/>    subnet_cidr = string<br/>  })</pre> | n/a | yes |
| <a name="input_node_groups"></a> [node\_groups](#input\_node\_groups) | Query/system and ingestor AKS worker pools. | <pre>object({<br/>    query = object({<br/>      vm_size   = string<br/>      count     = number<br/>      disk_size = number<br/>    })<br/>    ingestor = object({<br/>      vm_size   = string<br/>      count     = number<br/>      disk_size = number<br/>    })<br/>  })</pre> | n/a | yes |
| <a name="input_storage_account_name"></a> [storage\_account\_name](#input\_storage\_account\_name) | Globally unique, lowercase Azure Storage account name (3-24 letters or digits). | `string` | n/a | yes |
| <a name="input_tags"></a> [tags](#input\_tags) | Azure resource tags. | `map(string)` | `{}` | no |

## Outputs

| Name | Description |
| ---- | ----------- |
| <a name="output_cluster_name"></a> [cluster\_name](#output\_cluster\_name) | Name of the AKS cluster. |
| <a name="output_location"></a> [location](#output\_location) | Azure region. |
| <a name="output_resource_group_name"></a> [resource\_group\_name](#output\_resource\_group\_name) | Resource group containing the AKS cluster. |
| <a name="output_storage_access_key"></a> [storage\_access\_key](#output\_storage\_access\_key) | Blob access key used by the current Parseable Helm chart. Protect the infrastructure state. |
| <a name="output_storage_account_name"></a> [storage\_account\_name](#output\_storage\_account\_name) | Azure Blob storage account name. |
| <a name="output_storage_container_name"></a> [storage\_container\_name](#output\_storage\_container\_name) | Blob container used by Parseable. |
<!-- END_TF_DOCS -->

## License

This repository is licensed under the [GNU Affero General Public License v3.0](../../LICENSE).
