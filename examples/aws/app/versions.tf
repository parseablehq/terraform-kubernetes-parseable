terraform {
  required_version = ">= 1.11.0"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = ">= 6.59.0, < 7.0"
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

  config = {
    path = "${path.module}/../infra/terraform.tfstate"
  }
}

locals {
  region          = data.terraform_remote_state.infra.outputs.region
  cluster_name    = data.terraform_remote_state.infra.outputs.cluster_name
  s3_bucket_name  = data.terraform_remote_state.infra.outputs.s3_bucket_name
  s3_iam_role_arn = data.terraform_remote_state.infra.outputs.s3_iam_role_arn
}

provider "aws" {
  region = local.region
}

data "aws_eks_cluster" "parseable" {
  name = local.cluster_name
}

provider "helm" {
  kubernetes = {
    host                   = data.aws_eks_cluster.parseable.endpoint
    cluster_ca_certificate = base64decode(data.aws_eks_cluster.parseable.certificate_authority[0].data)
    exec = {
      api_version = "client.authentication.k8s.io/v1beta1"
      command     = "aws"
      args        = ["eks", "get-token", "--region", local.region, "--cluster-name", local.cluster_name]
    }
  }
}

provider "kubernetes" {
  host                   = data.aws_eks_cluster.parseable.endpoint
  cluster_ca_certificate = base64decode(data.aws_eks_cluster.parseable.certificate_authority[0].data)

  exec {
    api_version = "client.authentication.k8s.io/v1beta1"
    command     = "aws"
    args        = ["eks", "get-token", "--region", local.region, "--cluster-name", local.cluster_name]
  }
}
