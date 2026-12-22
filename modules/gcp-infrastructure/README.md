# Google Cloud infrastructure for Parseable

This module creates the Google Cloud infrastructure for Parseable:

- Required project APIs, a VPC and subnet, and Cloud NAT for private workers.
- A zonal GKE cluster with separate ingestor and query worker pools.
- A private Cloud Storage data bucket and a service account JSON key for Parseable.

It does not install Parseable.

## Usage

Use Terraform 1.11 or later, a Google Cloud project with billing enabled, and credentials allowed to create these resources. For local use, run `gcloud auth application-default login` and install `gke-gcloud-auth-plugin`. Save these three files in an `infra/` directory. Change the project ID, bucket name, API access IP, region, zone, network, and worker sizes in `terraform.tfvars`. The sample creates one ingestor worker and one query worker.

Save as `infra/main.tf`:

```hcl
terraform {
  required_version = ">= 1.11.0"

  required_providers {
    google = {
      source  = "hashicorp/google"
      version = ">= 6.0, < 7.0"
    }
  }
}

provider "google" {
  project = var.project_id
  region  = var.region
}

module "gcp_infrastructure" {
  source  = "parseablehq/parseable/kubernetes//modules/gcp-infrastructure"
  version = "~> 0.1.0"

  project_id              = var.project_id
  region                  = var.region
  zone                    = var.zone
  name                    = var.name
  kubernetes_version      = var.kubernetes_version
  network                 = var.network
  master_authorized_cidrs = var.master_authorized_cidrs
  node_groups             = var.node_groups
  bucket_name             = var.bucket_name
  labels                  = var.labels
}

output "project_id" {
  description = "Google Cloud project ID."
  value       = module.gcp_infrastructure.project_id
}

output "region" {
  description = "Google Cloud region."
  value       = module.gcp_infrastructure.region
}

output "zone" {
  description = "GKE cluster zone."
  value       = module.gcp_infrastructure.zone
}

output "cluster_name" {
  description = "Name of the GKE cluster."
  value       = module.gcp_infrastructure.cluster_name
}

output "bucket_name" {
  description = "Parseable Cloud Storage bucket name."
  value       = module.gcp_infrastructure.bucket_name
}

output "gcs_credentials_json" {
  description = "Sensitive GCS service account JSON required by the current chart."
  value       = module.gcp_infrastructure.gcs_credentials_json
  sensitive   = true
}
```

Save as `infra/variables.tf`:

```hcl
variable "project_id" {
  description = "Google Cloud project ID."
  type        = string
}

variable "region" {
  description = "Google Cloud region for GKE and Cloud Storage."
  type        = string
}

variable "zone" {
  description = "GKE cluster zone within the selected region."
  type        = string
}

variable "name" {
  description = "GKE cluster name and resource prefix."
  type        = string
}

variable "kubernetes_version" {
  description = "Optional minimum GKE version."
  type        = string
  default     = null
}

variable "network" {
  description = "Nonoverlapping node, Pod, Service, and control-plane CIDRs."
  type = object({
    nodes_cidr    = string
    pods_cidr     = string
    services_cidr = string
    master_cidr   = string
  })
}

variable "master_authorized_cidrs" {
  description = "Public CIDRs allowed to reach the GKE API."
  type        = list(string)
}

variable "node_groups" {
  description = "Ingestor and query worker pool sizes."
  type = object({
    ingestor = object({
      machine_type = string
      count        = number
      disk_size    = number
    })
    query = object({
      machine_type = string
      count        = number
      disk_size    = number
    })
  })
}

variable "bucket_name" {
  description = "Globally unique Parseable Cloud Storage bucket name."
  type        = string
}

variable "labels" {
  description = "Google Cloud resource labels."
  type        = map(string)
  default     = {}
}
```

Save as `infra/terraform.tfvars`:

```hcl
project_id  = "REPLACE_WITH_GCP_PROJECT_ID"
region      = "asia-south1"
zone        = "asia-south1-a"
name        = "parseable-gke"
bucket_name = "REPLACE_WITH_GLOBALLY_UNIQUE_BUCKET_NAME"

# Use the public IP from: curl https://checkip.amazonaws.com
master_authorized_cidrs = ["REPLACE_WITH_YOUR_PUBLIC_IP/32"]

network = {
  nodes_cidr    = "10.44.0.0/20"
  pods_cidr     = "10.48.0.0/16"
  services_cidr = "10.49.0.0/20"
  master_cidr   = "10.50.0.0/28"
}

# One worker per pool. Disk size is GiB per node.
node_groups = {
  ingestor = { machine_type = "e2-standard-2", count = 1, disk_size = 50 }
  query    = { machine_type = "e2-standard-2", count = 1, disk_size = 50 }
}

labels = { project = "parseable", managed_by = "terraform" }
```

`master_authorized_cidrs` controls the GKE Kubernetes API, not Parseable's UI. Get your public IP with `curl https://checkip.amazonaws.com` and add `/32`. Protect Terraform state because it contains the service account JSON key.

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
  create_namespace      = false
  release_name          = var.release_name
  chart_version         = var.chart_version
  deployment_mode       = "distributed"
  store_type            = "gcs-store"
  traefik               = var.traefik
  traefik_allowed_cidrs = var.traefik_allowed_cidrs

  image = var.image

  parseable_env = {
    username         = var.parseable_username
    password         = var.parseable_password
    "cluster.secret" = var.cluster_secret
    "gcs.url"        = "https://storage.googleapis.com"
    "gcs.bucket"     = local.bucket_name
  }

  parseable_env_revision = var.parseable_env_revision

  gcs_credentials = {
    secretName = kubernetes_secret_v1.gcs.metadata[0].name
    secretKey  = var.gcs_secret_key
    mountPath  = var.gcs_mount_path
  }

  replica_count = var.replica_count

  resources = var.resources

  persistence = var.persistence

  node_selectors = var.node_selectors

  depends_on = [kubernetes_secret_v1.gcs]
}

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

resource "kubernetes_namespace_v1" "parseable" {
  metadata { name = var.namespace }
}

# The current Parseable chart mounts a GCS service-account JSON file.
resource "kubernetes_secret_v1" "gcs" {
  metadata {
    name      = var.gcs_secret_name
    namespace = kubernetes_namespace_v1.parseable.metadata[0].name
  }

  data_wo          = { (var.gcs_secret_key) = local.gcs_credentials_json }
  data_wo_revision = var.gcs_secret_revision
  type             = "Opaque"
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

variable "gcs_secret_name" {
  description = "Kubernetes Secret holding the GCS service account JSON."
  type        = string
}

variable "gcs_secret_key" {
  description = "Key inside the GCS credentials Secret."
  type        = string
}

variable "gcs_mount_path" {
  description = "Path where the GCS credentials Secret is mounted."
  type        = string
}

variable "gcs_secret_revision" {
  description = "Increase when replacing the write-only GCS credentials Secret."
  type        = number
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
  description = "Set to 2 for the first Parseable credential change, then increase for each later change. Omit on first install."
  type        = number
  default     = null

  validation {
    condition     = var.parseable_env_revision == null ? true : var.parseable_env_revision >= 2 && floor(var.parseable_env_revision) == var.parseable_env_revision
    error_message = "parseable_env_revision must be an integer of 2 or greater when set."
  }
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
  ingestor = { staging = { enabled = true, size = "5Gi", storageClass = "standard-rwo" } }
  querier  = { hotTier = { enabled = true, size = "15Gi", storageClass = "standard-rwo" } }
  prism = {
    persistence = { enabled = false }
    cache       = { enabled = true, size = "5Gi", storageClass = "standard-rwo" }
  }
}

gcs_secret_name     = "parseable-gcs-key"
gcs_secret_key      = "key.json"
gcs_mount_path      = "/var/secrets/google"
gcs_secret_revision = 1

parseable_username = "admin"
parseable_password = "REPLACE_WITH_A_STRONG_PASSWORD"

# Generate once with: openssl rand -hex 8
cluster_secret = "REPLACE_WITH_A_STABLE_CLUSTER_SECRET"

# Find your public IP with: curl https://checkip.amazonaws.com
traefik_allowed_cidrs = ["REPLACE_WITH_YOUR_PUBLIC_IP/32"]

# Increase when changing Parseable credentials after the first apply.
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
