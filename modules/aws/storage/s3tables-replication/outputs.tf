output "id" {
  description = "Source table bucket ARN. The replication configurations have no ID or ARN of their own; they are identified by the source bucket and table ARNs."
  value       = var.source_table_bucket_arn
}

output "arn" {
  description = "Source table bucket ARN that the replication configurations belong to."
  value       = var.source_table_bucket_arn
}

output "name" {
  description = "Name of the replication role, the module's only named resource: <application>-<environment>-<name>-replication, hash-truncated above 64 characters."
  value       = module.role.name
}

output "role_arn" {
  description = "ARN of the replication role that S3 Tables assumes. Name it in each cross-account destination bucket policy and in each destination key policy."
  value       = module.role.arn
}

output "kms_key_arn" {
  description = "ARN of the source table bucket's customer managed KMS key, read back from the key. Never null."
  value       = data.aws_kms_key.this.arn
}

output "destination_table_bucket_arns" {
  description = "Map of destination key to destination table bucket ARN."
  value       = { for key, destination in var.destinations : key => destination.table_bucket_arn }
}

output "alarm_arns" {
  description = "Map of alarm key to alarm ARN. Empty when alarms are off."
  value       = module.alarms.alarm_arns
}
