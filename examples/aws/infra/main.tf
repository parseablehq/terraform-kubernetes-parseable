# AWS infrastructure only. The Kubernetes example installs Parseable afterward.
module "aws_infrastructure" {
  # Registry: source = "parseablehq/parseable/kubernetes//modules/aws-infrastructure"
  # Registry: version = "~> 0.1.0"
  source = "../../../modules/aws-infrastructure"

  name                                 = var.name
  availability_zones                   = var.availability_zones
  network                              = var.network
  kubernetes_version                   = var.kubernetes_version
  node_groups                          = var.node_groups
  node_ami_type                        = var.node_ami_type
  cluster_endpoint_public_access_cidrs = var.cluster_endpoint_public_access_cidrs
  s3_bucket_name                       = var.s3_bucket_name
  tags                                 = var.tags
}
