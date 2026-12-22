# Enterprise distributed test on two AKS workers.
# AKS and Blob storage are created first in ../infra.
module "parseable" {
  # Registry: source = "parseablehq/parseable/kubernetes"
  # Registry: version = "~> 0.1.0"
  source = "../../.."

  namespace             = "parseable"
  release_name          = "parseable"
  chart_version         = "3.2.8"
  deployment_mode       = "distributed"
  store_type            = "blob-store"
  traefik               = true
  traefik_allowed_cidrs = var.traefik_allowed_cidrs

  image = {
    enterprise = true
    tag        = "v3.2.8"
  }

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

  persistence = {
    ingestor = {
      staging = { enabled = true, size = "5Gi", storageClass = "managed-csi" }
    }
    querier = {
      hotTier = { enabled = true, size = "15Gi", storageClass = "managed-csi" }
    }
    prism = {
      persistence = { enabled = false }
      cache       = { enabled = true, size = "5Gi", storageClass = "managed-csi" }
    }
  }

  node_selectors = {
    ingestor = { role = "ingestor" }
    querier  = { role = "query" }
    prism    = { role = "query" }
  }
}
