output "cluster_name" {
  description = "EKS cluster name."
  value       = module.eks.cluster_name
}

output "aws_region" {
  description = "AWS region used by the EKS cluster and S3 bucket."
  value       = data.aws_region.current.region
}

output "cluster_endpoint" {
  description = "Kubernetes API endpoint."
  value       = module.eks.cluster_endpoint
}

output "s3_bucket_name" {
  description = "Parseable data bucket."
  value       = aws_s3_bucket.parseable.bucket
}

output "parseable_role_arn" {
  description = "IAM role to annotate the Parseable service account with."
  value       = aws_iam_role.parseable.arn
}

output "ebs_csi_addon_id" {
  description = "EBS CSI driver add-on used for persistent volumes."
  value       = aws_eks_addon.ebs_csi.id
}
