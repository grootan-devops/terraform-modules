output "id" {
  description = "Serverless cache ID (its name)."
  value       = aws_elasticache_serverless_cache.this.id
}

output "arn" {
  description = "Serverless cache ARN."
  value       = aws_elasticache_serverless_cache.this.arn
}

output "name" {
  description = "Cache name as rendered by the module: <application>-<environment>-<name>, hash-truncated to 40 characters."
  value       = local.id
}

output "kms_key_arn" {
  description = "ARN of the caller's KMS key, read back by the inline key check. Never null."
  value       = data.aws_kms_key.this.arn
}

output "endpoint" {
  description = "Endpoint address for reads and writes (TLS required)."
  value       = one(aws_elasticache_serverless_cache.this.endpoint[*].address)
}

output "port" {
  description = "Port of endpoint: 6379 for valkey, 11211 for memcached."
  value       = local.ports.primary
}

output "reader_endpoint" {
  description = "Endpoint address for low-latency, eventually consistent reads (TLS required)."
  value       = one(aws_elasticache_serverless_cache.this.reader_endpoint[*].address)
}

output "reader_port" {
  description = "Port of reader_endpoint: 6380 for valkey, 11212 for memcached."
  value       = local.ports.reader
}

output "security_group_id" {
  description = "ID of the module-owned security group. Client security groups need egress to it on port and reader_port."
  value       = aws_security_group.this.id
}

output "user_group_id" {
  description = "ID of the user group attached to the cache: the module-created group, or access.user_group_id. Null for memcached."
  value       = local.user_group_id
}

output "user_ids" {
  description = "Map of access.users key to ElastiCache user ID (also the user name clients authenticate with). Empty for memcached and with access.user_group_id."
  value       = { for key, user in aws_elasticache_user.this : key => user.user_id }
}

output "user_arns" {
  description = "Map of access.users key to ElastiCache user ARN. Empty for memcached and with access.user_group_id."
  value       = { for key, user in aws_elasticache_user.this : key => user.arn }
}

output "connect_policy_json" {
  description = "IAM policy document granting elasticache:Connect on this cache and each module-created user. Attach it to the client roles. Null for memcached and with access.user_group_id."
  value       = local.connect_policy_json
}

output "alarm_arns" {
  description = "Map of alarm key to alarm ARN. Empty when alarms.create is false."
  value       = module.alarm.alarm_arns
}
