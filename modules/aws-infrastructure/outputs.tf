output "cluster_name" {
  description = "Name of the created EKS cluster."
  value       = module.eks.cluster_name
}

output "cluster_endpoint" {
  description = "Kubernetes API endpoint of the EKS cluster."
  value       = module.eks.cluster_endpoint
}

output "s3_bucket_name" {
  description = "Name of the Parseable data bucket."
  value       = aws_s3_bucket.parseable.id
}

output "s3_iam_role_arn" {
  description = "IAM role ARN for the Parseable Kubernetes service account."
  value       = module.parseable_s3_irsa.arn
}

output "vpc_id" {
  description = "ID of the created VPC."
  value       = module.vpc.vpc_id
}
