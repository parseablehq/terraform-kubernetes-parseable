# Prerequisites:
# 1. A Kubernetes cluster with kubectl access.
# 2. A StorageClass for persistent volumes.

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

  # Single pod with local storage
  deployment_mode = "standalone"
  store_type      = "local-store"

  # Enterprise image; omit this block to use the OSS image
  image = {
    enterprise = true
    image      = "quay.io/parseablehq/parseable-enterprise"
    tag        = "latest"
    policy     = "IfNotPresent"
  }

  # Admin credentials; use secretName here to reference an existing Secret
  parseable_env = {
    username = var.parseable_username
    password = var.parseable_password
  }

  # CPU and memory for the Parseable pod
  resources = {
    standalone = {
      requests = { cpu = "250m", memory = "250Mi" }
      limits   = { cpu = "500m", memory = "1Gi" }
    }
  }

  # Data and staging volumes; set the StorageClass in terraform.tfvars
  persistence = {
    standalone = {
      data = {
        enabled      = true
        storageClass = var.storage_class
        size         = "10Gi"
      }
      staging = {
        enabled      = true
        storageClass = var.storage_class
        size         = "10Gi"
      }
    }
  }

  # Optional: put other chart settings in values.yaml beside this file
  # extra_values = [file("${path.module}/values.yaml")]
}
