# Enterprise distributed test on two EKS workers.
# EKS and S3 are created first in ../infra.
resource "kubernetes_storage_class_v1" "gp3" {
  metadata { name = "parseable-gp3" }

  storage_provisioner    = "ebs.csi.aws.com"
  volume_binding_mode    = "WaitForFirstConsumer"
  allow_volume_expansion = true

  parameters = { type = "gp3", encrypted = "true" }
}

module "parseable" {
  # Registry: source = "parseablehq/parseable/kubernetes"
  # Registry: version = "~> 0.1.0"
  source = "../../.."

  namespace             = "parseable"
  release_name          = "parseable"
  chart_version         = "3.2.8"
  deployment_mode       = "distributed"
  store_type            = "s3-store"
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
    "s3.url"         = "https://s3.${local.region}.amazonaws.com"
    "s3.bucket"      = local.s3_bucket_name
    "s3.region"      = local.region
  }

  parseable_env_revision = var.parseable_env_revision

  replica_count = {
    ingestor = 2
    querier  = 1
    prism    = 1
  }

  # Small test requests for the two t3.large workers.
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
      staging = {
        enabled      = true
        size         = "5Gi"
        storageClass = kubernetes_storage_class_v1.gp3.metadata[0].name
      }
    }
    querier = {
      hotTier = {
        enabled      = true
        size         = "15Gi"
        storageClass = kubernetes_storage_class_v1.gp3.metadata[0].name
      }
    }
    prism = {
      persistence = { enabled = false }
      cache = {
        enabled      = true
        size         = "5Gi"
        storageClass = kubernetes_storage_class_v1.gp3.metadata[0].name
      }
    }
  }

  node_selectors = {
    ingestor = { role = "ingestor" }
    querier  = { role = "query" }
    prism    = { role = "query" }
  }

  service_account = {
    create = true
    name   = "parseable"
    annotations = {
      "eks.amazonaws.com/role-arn" = local.s3_iam_role_arn
    }
  }

  depends_on = [kubernetes_storage_class_v1.gp3]
}
