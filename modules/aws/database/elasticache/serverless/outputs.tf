output "id" {
  description = "Name of the cache, which is its ID in AWS. IAM users sign their token with it."
  type        = string
  value       = aws_elasticache_serverless_cache.this.id
}

output "arn" {
  description = "ARN of the cache."
  type        = string
  value       = aws_elasticache_serverless_cache.this.arn
}

output "endpoint" {
  description = "Address of the cache, always with TLS. Pass it with port to the environment variables of the app, for example in compute/lambda or compute/ecs."
  type        = string
  value       = aws_elasticache_serverless_cache.this.endpoint[0].address
}

output "reader_endpoint" {
  description = "Address for reads that may be some milliseconds old. Use it with reader_port. Null when AWS gives none."
  type        = string
  value       = try(aws_elasticache_serverless_cache.this.reader_endpoint[0].address, null)
}

output "port" {
  description = "Port of the cache: 6379, or 11211 for Memcached. Pass it to the rule of the cache in network/security-group."
  type        = number
  value       = local.ports.primary
}

output "reader_port" {
  description = "Port for reads: 6380, or 11212 for Memcached. Open it too in network/security-group: many clients connect to both ports."
  type        = number
  value       = local.ports.reader
}

output "user_names" {
  description = "Label of users to the name that the app uses for the login, for its environment variables. Empty without users."
  type        = map(string)
  value       = { for label, user in aws_elasticache_user.this : label => user.user_name }
}

output "connect_policy_json" {
  description = "Label of each IAM user to the IAM policy that logs in as this user, at this cache only. For inline_policies of security/iam/role. Users with a password are not in it."
  type        = map(string)
  value       = local.connect_policy_json
}

output "alarm_arns" {
  description = "Alarm key to alarm ARN, for a composite alarm. Empty when alarms are off."
  type        = map(string)
  value       = module.alarms.alarm_arns
}
