# Root Terraform Outputs

output "vpc_id" {
  description = "The ID of the primary VPC network"
  value       = module.vpc.vpc_id
}

output "eks_cluster_name" {
  description = "The EKS Cluster control plane name"
  value       = module.eks.cluster_name
}

output "eks_cluster_endpoint" {
  description = "The connection endpoint for EKS API interactions"
  value       = module.eks.cluster_endpoint
}

output "rds_cluster_endpoint" {
  description = "The writer endpoint for the Aurora Database cluster"
  value       = module.rds.db_cluster_endpoint
}

output "s3_vault_bucket_name" {
  description = "The name of the documents S3 bucket vault"
  value       = module.s3.bucket_id
}

output "kms_key_arn" {
  description = "The Customer Managed Encryption Key ARN"
  value       = module.security.kms_key_arn
}

output "sns_alerts_topic_arn" {
  description = "The SNS topic ARN for cost and budget notifications"
  value       = module.cloudwatch.sns_topic_arn
}
