output "id" {
  description = "Cluster ID (the cluster name)."
  value       = aws_eks_cluster.this.id
}

output "name" {
  description = "Cluster name: <application>-<environment>-<name>."
  value       = aws_eks_cluster.this.name
}

output "arn" {
  description = "Cluster ARN."
  value       = aws_eks_cluster.this.arn
}

output "endpoint" {
  description = "Kubernetes API server endpoint URL."
  value       = aws_eks_cluster.this.endpoint
}

output "kms_key_arn" {
  description = "ARN of the KMS key that encrypts the cluster's Kubernetes API data and the control-plane log group, read back from the cluster's encryption configuration."
  value       = one(flatten([for config in aws_eks_cluster.this.encryption_config : config.provider[*].key_arn]))
}

output "role_arn" {
  description = "ARN of the cluster IAM role (trusted by eks.amazonaws.com, AmazonEKSClusterPolicy attached)."
  value       = module.cluster_role.arn
}

output "oidc_issuer_url" {
  description = "OpenID Connect issuer URL of the cluster, for security/iam/identity-provider. null when EKS does not return an identity block."
  value       = try(one(flatten([for identity in aws_eks_cluster.this.identity : identity.oidc[*].issuer])), null)
}

output "cluster_security_group_id" {
  description = "ID of the security group EKS creates for the cluster. Allow ingress from it on downstream databases and caches."
  value       = one(aws_eks_cluster.this.vpc_config[*].cluster_security_group_id)
}

output "security_group_id" {
  description = "ID of the additional control-plane security group the module creates. null when security_group.create = false."
  value       = one(aws_security_group.this[*].id)
}

output "certificate_authority_data" {
  description = "Base64-encoded cluster certificate authority data for kubeconfig. Public data, not a secret."
  value       = try(one(aws_eks_cluster.this.certificate_authority[*].data), null)
}

output "kubernetes_version" {
  description = "Kubernetes minor version of the cluster."
  value       = aws_eks_cluster.this.version
}

output "platform_version" {
  description = "EKS platform version of the cluster."
  value       = aws_eks_cluster.this.platform_version
}

output "vpc_id" {
  description = "ID of the cluster VPC."
  value       = one(aws_eks_cluster.this.vpc_config[*].vpc_id)
}

output "log_group_arn" {
  description = "ARN of the control-plane log group. null when logging.types is empty."
  value       = one(module.log_group[*].arn)
}

output "log_group_name" {
  description = "Name of the control-plane log group (/aws/eks/<cluster>/cluster). null when logging.types is empty."
  value       = one(module.log_group[*].name)
}

output "backup_plan_arn" {
  description = "ARN of the AWS Backup plan that backs up the cluster. null when backup.create = false."
  value       = var.backup.create ? module.backup[0].plan_arns["cluster"] : null
}

output "backup_vault_arn" {
  description = "ARN of the backup vault (created or existing). null when backup.create = false."
  value       = one(module.backup[*].arn)
}

output "access_entry_arns" {
  description = "Map of access entry key to access entry ARN."
  value       = { for key, entry in aws_eks_access_entry.this : key => entry.access_entry_arn }
}

output "alarm_arns" {
  description = "Map of alarm key to alarm ARN. Empty when alarms are off."
  value       = module.alarms.alarm_arns
}
