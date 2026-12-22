output "cluster_name" {
  description = "EKS cluster name for the Parseable deployment."
  value       = module.aws_infrastructure.cluster_name
}

output "s3_bucket_name" {
  description = "S3 bucket for Parseable data."
  value       = module.aws_infrastructure.s3_bucket_name
}

output "region" {
  description = "AWS region for the Parseable installation."
  value       = var.region
}

output "s3_iam_role_arn" {
  description = "IAM role for the Parseable Kubernetes service account."
  value       = module.aws_infrastructure.s3_iam_role_arn
}
