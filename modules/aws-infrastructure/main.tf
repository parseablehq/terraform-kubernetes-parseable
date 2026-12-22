# Network for EKS and public load balancers.
module "vpc" {
  source  = "terraform-aws-modules/vpc/aws"
  version = "~> 5.0"

  name = var.name
  cidr = var.network.vpc_cidr

  azs             = var.availability_zones
  public_subnets  = var.network.public_subnets
  private_subnets = var.network.private_subnets

  enable_nat_gateway = true
  single_nat_gateway = var.network.single_nat_gateway
  create_igw         = true

  public_subnet_tags  = { "kubernetes.io/role/elb" = "1" }
  private_subnet_tags = { "kubernetes.io/role/internal-elb" = "1" }

  tags = var.tags
}

# EKS and the requested worker node groups.
module "eks" {
  source  = "terraform-aws-modules/eks/aws"
  version = "~> 21.0"

  name               = var.name
  kubernetes_version = var.kubernetes_version

  vpc_id     = module.vpc.vpc_id
  subnet_ids = module.vpc.private_subnets

  endpoint_public_access                   = true
  endpoint_private_access                  = true
  endpoint_public_access_cidrs             = var.cluster_endpoint_public_access_cidrs
  enable_cluster_creator_admin_permissions = true
  create_cloudwatch_log_group              = false

  addons = {
    coredns    = { most_recent = true }
    kube-proxy = { most_recent = true }
    vpc-cni    = { most_recent = true, before_compute = true }
    aws-ebs-csi-driver = {
      most_recent              = true
      service_account_role_arn = module.ebs_csi_driver_irsa.arn
    }
  }

  eks_managed_node_groups = {
    for name, group in var.node_groups : name => {
      ami_type                   = var.node_ami_type
      iam_role_attach_cni_policy = true
      instance_types             = group.instance_types
      min_size                   = group.min_size
      max_size                   = group.max_size
      desired_size               = group.desired_size
      disk_size                  = group.disk_size
      subnet_ids                 = group.subnet_indices == null ? module.vpc.private_subnets : [for index in group.subnet_indices : module.vpc.private_subnets[index]]
      use_custom_launch_template = false
      labels                     = group.labels
      taints                     = { for index, taint in group.taints : tostring(index) => taint }
      tags                       = merge(var.tags, group.tags)
    }
  }

  tags = var.tags
}

# Give the EBS CSI controller permission to create persistent volumes.
module "ebs_csi_driver_irsa" {
  source  = "terraform-aws-modules/iam/aws//modules/iam-role-for-service-accounts"
  version = "~> 6.0"

  name                  = "${var.name}-ebs-csi"
  attach_ebs_csi_policy = true

  oidc_providers = {
    main = {
      provider_arn               = module.eks.oidc_provider_arn
      namespace_service_accounts = ["kube-system:ebs-csi-controller-sa"]
    }
  }

  tags = var.tags
}

# Parseable data bucket.
resource "aws_s3_bucket" "parseable" {
  bucket = var.s3_bucket_name
  tags   = var.tags
}

resource "aws_s3_bucket_public_access_block" "parseable" {
  bucket = aws_s3_bucket.parseable.id

  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

resource "aws_s3_bucket_server_side_encryption_configuration" "parseable" {
  bucket = aws_s3_bucket.parseable.id

  rule {
    apply_server_side_encryption_by_default {
      sse_algorithm = "AES256"
    }
  }
}

# Allow only the Parseable service account to read and write this bucket.
data "aws_iam_policy_document" "parseable_s3" {
  statement {
    actions   = ["s3:ListBucket", "s3:GetBucketLocation"]
    resources = [aws_s3_bucket.parseable.arn]
  }

  statement {
    actions   = ["s3:GetObject", "s3:PutObject", "s3:DeleteObject"]
    resources = ["${aws_s3_bucket.parseable.arn}/*"]
  }
}

resource "aws_iam_policy" "parseable_s3" {
  name_prefix = "${var.name}-parseable-s3-"
  policy      = data.aws_iam_policy_document.parseable_s3.json
  tags        = var.tags
}

module "parseable_s3_irsa" {
  source  = "terraform-aws-modules/iam/aws//modules/iam-role-for-service-accounts"
  version = "~> 6.0"

  name          = "${var.name}-parseable-s3"
  create_policy = false
  policies      = { parseable_s3 = aws_iam_policy.parseable_s3.arn }

  oidc_providers = {
    main = {
      provider_arn               = module.eks.oidc_provider_arn
      namespace_service_accounts = ["${var.parseable_namespace}:${var.parseable_service_account_name}"]
    }
  }

  tags = var.tags
}
