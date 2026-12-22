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
