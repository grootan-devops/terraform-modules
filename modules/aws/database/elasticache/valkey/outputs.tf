output "id" {
  description = "Replication group ID."
  value       = aws_elasticache_replication_group.this.id
}

output "arn" {
  description = "Replication group ARN."
  value       = aws_elasticache_replication_group.this.arn
}

output "name" {
  description = "Replication group ID as rendered by the module: <application>-<environment>-<name>, hash-truncated to 40 characters."
  value       = local.id
}

output "kms_key_arn" {
  description = "ARN of the caller's KMS key, read back by the inline key check. Never null."
  value       = data.aws_kms_key.this.arn
}

output "endpoint" {
  description = "Connection endpoint (TLS required). Cluster mode disabled: the primary endpoint. Cluster mode enabled: the configuration endpoint."
  value       = local.cluster_mode_enabled ? aws_elasticache_replication_group.this.configuration_endpoint_address : aws_elasticache_replication_group.this.primary_endpoint_address
}

output "reader_endpoint" {
  description = "Reader endpoint that spreads reads over the replicas. Null with cluster mode enabled (clients discover replicas through the configuration endpoint)."
  value       = local.cluster_mode_enabled ? null : aws_elasticache_replication_group.this.reader_endpoint_address
}

output "port" {
  description = "Port clients connect to (6379)."
  value       = aws_elasticache_replication_group.this.port
}

output "security_group_id" {
  description = "ID of the module-owned security group. Client security groups need egress on TCP 6379 to it."
  value       = aws_security_group.this.id
}

output "subnet_group_name" {
  description = "Name of the module-owned cache subnet group."
  value       = aws_elasticache_subnet_group.this.name
}

output "parameter_group_name" {
  description = "Name of the module-owned parameter group."
  value       = aws_elasticache_parameter_group.this.name
}

output "user_group_id" {
  description = "ID of the user group attached to the cache: the module-created group, or access.user_group_id."
  value       = local.user_group_id
}

output "user_ids" {
  description = "Map of access.users key to ElastiCache user ID (also the user name clients authenticate with). Empty when access.user_group_id is used."
  value       = { for key, user in aws_elasticache_user.this : key => user.user_id }
}

output "user_arns" {
  description = "Map of access.users key to ElastiCache user ARN. Empty when access.user_group_id is used."
  value       = { for key, user in aws_elasticache_user.this : key => user.arn }
}

output "connect_policy_json" {
  description = "IAM policy document granting elasticache:Connect on this replication group and each IAM-authenticated user. Attach it to the client roles. Null when no user has authentication = \"iam\"."
  value       = local.connect_policy_json
}

output "log_group_arns" {
  description = "Map of log type (slow_log, engine_log) to log group ARN. Empty when logging is off."
  value       = { for key, log_group in module.log_group : key => log_group.arn }
}

output "log_group_names" {
  description = "Map of log type (slow_log, engine_log) to log group name. Empty when logging is off."
  value       = { for key, log_group in module.log_group : key => log_group.name }
}

output "autoscaling_resource_id" {
  description = "Application Auto Scaling resource ID, replication-group/<id>. Null with cluster mode disabled (Auto Scaling supports cluster mode enabled only)."
  value       = local.cluster_mode_enabled ? "replication-group/${aws_elasticache_replication_group.this.id}" : null
}

output "alarm_arns" {
  description = "Map of alarm key (<kind>_<node suffix>) to alarm ARN. Empty when alarms.create is false."
  value       = module.alarm.alarm_arns
}
