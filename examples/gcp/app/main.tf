# Enterprise distributed test on two GKE workers.
# GKE and Cloud Storage are created first in ../infra.
resource "kubernetes_namespace_v1" "parseable" {
  metadata { name = "parseable" }
}

# The current Parseable chart mounts a GCS service-account JSON file.
resource "kubernetes_secret_v1" "gcs" {
  metadata {
    name      = "parseable-gcs-key"
    namespace = kubernetes_namespace_v1.parseable.metadata[0].name
  }

  data_wo          = { "key.json" = local.gcs_credentials_json }
  data_wo_revision = 1
  type             = "Opaque"
}

module "parseable" {
  # Registry: source = "parseablehq/parseable/kubernetes"
  # Registry: version = "~> 0.1.0"
  source = "../../.."

  namespace             = kubernetes_namespace_v1.parseable.metadata[0].name
  create_namespace      = false
  release_name          = "parseable"
  chart_version         = "3.2.8"
  deployment_mode       = "distributed"
  store_type            = "gcs-store"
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
    "gcs.url"        = "https://storage.googleapis.com"
    "gcs.bucket"     = local.bucket_name
  }

  parseable_env_revision = var.parseable_env_revision

  gcs_credentials = {
    secretName = kubernetes_secret_v1.gcs.metadata[0].name
    secretKey  = "key.json"
    mountPath  = "/var/secrets/google"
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

  persistence = {
    ingestor = {
      staging = { enabled = true, size = "5Gi", storageClass = "standard-rwo" }
    }
    querier = {
      hotTier = { enabled = true, size = "15Gi", storageClass = "standard-rwo" }
    }
    prism = {
      persistence = { enabled = false }
      cache       = { enabled = true, size = "5Gi", storageClass = "standard-rwo" }
    }
  }

  node_selectors = {
    ingestor = { role = "ingestor" }
    querier  = { role = "query" }
    prism    = { role = "query" }
  }

  depends_on = [kubernetes_secret_v1.gcs]
}
