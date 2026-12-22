terraform {
  required_version = ">= 1.11.0"

  required_providers {
    google = {
      source  = "hashicorp/google"
      version = ">= 6.0, < 7.0"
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
  project_id           = data.terraform_remote_state.infra.outputs.project_id
  region               = data.terraform_remote_state.infra.outputs.region
  zone                 = data.terraform_remote_state.infra.outputs.zone
  cluster_name         = data.terraform_remote_state.infra.outputs.cluster_name
  bucket_name          = data.terraform_remote_state.infra.outputs.bucket_name
  gcs_credentials_json = data.terraform_remote_state.infra.outputs.gcs_credentials_json
}

provider "google" {
  project = local.project_id
  region  = local.region
}

data "google_container_cluster" "parseable" {
  name     = local.cluster_name
  project  = local.project_id
  location = local.zone
}

provider "helm" {
  kubernetes = {
    host                   = "https://${data.google_container_cluster.parseable.endpoint}"
    cluster_ca_certificate = base64decode(data.google_container_cluster.parseable.master_auth[0].cluster_ca_certificate)
    exec = {
      api_version = "client.authentication.k8s.io/v1beta1"
      command     = "gke-gcloud-auth-plugin"
      args        = ["--use_application_default_credentials"]
    }
  }
}

provider "kubernetes" {
  host                   = "https://${data.google_container_cluster.parseable.endpoint}"
  cluster_ca_certificate = base64decode(data.google_container_cluster.parseable.master_auth[0].cluster_ca_certificate)

  exec {
    api_version = "client.authentication.k8s.io/v1beta1"
    command     = "gke-gcloud-auth-plugin"
    args        = ["--use_application_default_credentials"]
  }
}
