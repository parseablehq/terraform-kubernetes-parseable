# Prerequisites:
# 1. AWS credentials allowed to create VPC, EKS, IAM, and S3 resources.
# 2. Terraform and AWS CLI; kubectl for checking the cluster after installation.
#    This example creates the cluster, StorageClass, and S3 bucket.

# Usage:
# 1. Copy terraform.tfvars.example to terraform.tfvars and fill in the values.
# 2. Run `terraform init`.
# 3. Run `terraform apply -target='module.parseable.module.aws_infrastructure'`
#    to create the AWS infrastructure.
# 4. Run `aws eks update-kubeconfig --region <aws_region> --name parseable-eks`.
# 5. Run `terraform plan`, then `terraform apply` to install Parseable.

module "parseable" {
  # source  = "parseablehq/parseable/kubernetes"
  # version = "~> 0.1.0"
  # Local source for testing this example, switch to registry source for production use:
  source = "../.."

  create_aws_infrastructure = true
  aws_config = {
    name                         = "parseable-eks"
    endpoint_public_access_cidrs = var.eks_api_access_cidrs

    # Set these for your expected workload.
    node = {
      instance_type = "t3.medium"
      count         = 2
      disk_size     = 30
    }

    # Optional: set a specific name for the new S3 bucket.
    s3_bucket_name = "parseable-eks-bucket"
  }

  namespace       = "parseable"
  release_name    = "parseable"
  chart_version   = "3.2.8"
  deployment_mode = "distributed"
  store_type      = "s3-store"

  parseable_env = {
    username         = var.parseable_username
    password         = var.parseable_password
    "cluster.secret" = var.cluster_secret
  }
  image = { enterprise = true, tag = "latest" }

  # Pod counts and CPU/memory for this example.
  replica_count = {
    ingestor = 2
    querier  = 1
    prism    = 1
  }

  resources = {
    ingestor = {
      requests = { cpu = "250m", memory = "1Gi" }
      limits   = { cpu = "500m", memory = "4Gi" }
    }
    querier = {
      requests = { cpu = "250m", memory = "1Gi" }
      limits   = { cpu = "500m", memory = "4Gi" }
    }
    prism = {
      requests = { cpu = "500m", memory = "1Gi" }
      limits   = { cpu = "1", memory = "2Gi" }
    }
  }

  # One public LoadBalancer for the UI and one for the ingestors.
  service_types = {
    ingestor = "LoadBalancer"
    querier  = "ClusterIP"
    prism    = "LoadBalancer"
  }

  # EBS volumes use gp3. Parseable's durable data goes to S3.
  persistence = {
    ingestor = {
      staging = {
        enabled      = true
        size         = "5Gi"
        storageClass = "parseable-gp3"
      }
    }
    querier = {
      hotTier = {
        enabled      = true
        size         = "50Gi"
        storageClass = "parseable-gp3"
      }
    }
    prism = {
      persistence = {
        enabled      = false
        size         = "5Gi"
        storageClass = "parseable-gp3"
      }
      cache = {
        enabled      = false
        size         = "5Gi"
        storageClass = "parseable-gp3"
      }
    }
  }
}

data "kubernetes_service_v1" "prism" {
  metadata {
    name      = "parseable-prism-service"
    namespace = "parseable"
  }

  depends_on = [module.parseable]
}

data "kubernetes_service_v1" "ingestor" {
  metadata {
    name      = "parseable-ingestor-service"
    namespace = "parseable"
  }

  depends_on = [module.parseable]
}
