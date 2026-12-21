# Prerequisites:
# 1. A Kubernetes cluster with kubectl access.
# 2. A StorageClass for persistent volumes.
# 3. An S3-compatible bucket for Parseable's data store.

# Usage:
# 1. Copy terraform.tfvars.example to terraform.tfvars and fill in the values.
# 2. Run `terraform init` to initialize the Terraform.
# 3. Run `terraform plan` to see the execution plan.
# 4. Run `terraform apply` to deploy Parseable to your Kubernetes cluster.

module "parseable" {
  # source  = "parseablehq/parseable/kubernetes"
  # version = "~> 0.1.0"
  # Local source for testing this example, switch to registry source for production use:
  source = "../.."

  # Helm release and Kubernetes namespace
  namespace     = "parseable"
  release_name  = "parseable"
  chart_version = "3.2.8"

  # S3-compatible object store
  deployment_mode = "distributed"
  store_type      = "s3-store"

  # Enterprise image; omit this block to use the OSS image
  image = {
    enterprise = true
    image      = "quay.io/parseablehq/parseable-enterprise"
    tag        = "latest"
    policy     = "IfNotPresent"
  }

  # Admin, cluster secret, and object store credentials
  parseable_env = {
    username         = var.parseable_username
    password         = var.parseable_password
    "cluster.secret" = var.cluster_secret
    "s3.url"         = var.s3_url
    "s3.access.key"  = var.s3_access_key
    "s3.secret.key"  = var.s3_secret_key
    "s3.region"      = var.s3_region
    "s3.bucket"      = var.s3_bucket
  }

  # Number of pods per component
  replica_count = {
    ingestor = 1
    querier  = 1
    prism    = 1
  }

  # CPU and memory for each pod
  resources = {
    ingestor = {
      requests = { cpu = "1", memory = "512Mi" }
      limits   = { cpu = "2", memory = "2Gi" }
    }
    querier = {
      requests = { cpu = "1", memory = "512Mi" }
      limits   = { cpu = "2", memory = "2Gi" }
    }
    prism = {
      requests = { cpu = "1", memory = "512Mi" }
      limits   = { cpu = "2", memory = "2Gi" }
    }
  }

  # Kubernetes Service type for each component
  service_types = {
    ingestor = "ClusterIP"
    querier  = "ClusterIP"
    prism    = "ClusterIP"
  }

  # Volumes for each component; set the StorageClass in terraform.tfvars
  persistence = {
    ingestor = {
      staging = {
        enabled      = true
        size         = "5Gi"
        storageClass = var.storage_class
      }
    }
    querier = {
      hotTier = {
        enabled      = true
        size         = "15Gi"
        storageClass = var.storage_class
      }
    }
    prism = {
      persistence = {
        enabled = false
      }
      cache = {
        enabled      = true
        size         = "5Gi"
        storageClass = var.storage_class
      }
    }
  }

  # Optional: put other chart settings in values.yaml beside this file
  # extra_values = [file("${path.module}/values.yaml")]
}
