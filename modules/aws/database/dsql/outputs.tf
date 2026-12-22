output "id" {
  description = "Cluster identifier (26 characters, assigned by AWS). The ClusterId alarm dimension and the identifier other DSQL resources take."
  value       = aws_dsql_cluster.this.identifier
}

output "arn" {
  description = "Cluster ARN. Scope consumer IAM policies (dsql:DbConnect or dsql:DbConnectAdmin) to it."
  value       = aws_dsql_cluster.this.arn
}

output "name" {
  description = "Rendered name <application>-<environment>-<name>, the cluster's Name tag value. Aurora DSQL clusters have no name argument."
  value       = local.rendered_name
}

output "kms_key_arn" {
  description = "The caller's KMS key ARN, read back by the inline key check. Never null."
  value       = data.aws_kms_key.this.arn
}

output "endpoint" {
  description = "Cluster endpoint <id>.dsql.<region>.on.aws, built from the cluster identifier and the provider's Region because the provider exports no endpoint attribute. With the default resource policy, connections must arrive through an interface VPC endpoint (vpc_endpoint_service_name)."
  value       = local.endpoint
}

output "backup_plan_arn" {
  description = "ARN of the AWS Backup plan that backs up the cluster. null when backup.create = false."
  value       = one(module.backup[*].backup_plan_arn)
}

output "backup_vault_arn" {
  description = "ARN of the backup vault (created or existing). null when backup.create = false."
  value       = one(module.backup[*].vault_arn)
}

output "vpc_endpoint_service_name" {
  description = "VPC endpoint service name of the cluster. Create an interface VPC endpoint with it; with the default resource policy clients must connect through a VPC."
  value       = aws_dsql_cluster.this.vpc_endpoint_service_name
}

output "encryption_status" {
  description = "Encryption status reported by AWS (for example ENABLED, or KMS_KEY_INACCESSIBLE when the key is disabled or its policy denies Aurora DSQL). Null until AWS reports it."
  value       = try(aws_dsql_cluster.this.encryption_details[0].encryption_status, null)
}

output "peer_cluster_arns" {
  description = "Peer cluster ARNs given in multi_region.peer_cluster_arns. Null when multi_region is off; an empty set for a multi-Region cluster without peers yet."
  value       = var.multi_region == null ? null : var.multi_region.peer_cluster_arns
}

output "alarm_arns" {
  description = "Map of alarm key to alarm ARN. Empty when alarms are off."
  value       = module.alarms.alarm_arns
}
