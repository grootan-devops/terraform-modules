output "id" {
  description = "Name of the cache, which is its ID in AWS. IAM users sign their token with it."
  type        = string
  value       = local.serverless ? aws_elasticache_serverless_cache.this[0].id : local.memcached ? aws_elasticache_cluster.this[0].id : aws_elasticache_replication_group.this[0].id
}

output "arn" {
  description = "ARN of the cache: a serverless cache, a replication group, or a cluster for Memcached on nodes."
  type        = string
  value       = local.serverless ? aws_elasticache_serverless_cache.this[0].arn : local.memcached ? aws_elasticache_cluster.this[0].arn : aws_elasticache_replication_group.this[0].arn
}

output "endpoint" {
  description = "Address of the cache. For a cluster it is the primary, the configuration endpoint with cluster_mode, or the discovery endpoint for Memcached. Pass it with port to the environment variables of the app, for example in compute/lambda or compute/ecs."
  type        = string
  value       = local.serverless ? aws_elasticache_serverless_cache.this[0].endpoint[0].address : local.memcached ? aws_elasticache_cluster.this[0].cluster_address : local.sharded_engine ? aws_elasticache_replication_group.this[0].configuration_endpoint_address : aws_elasticache_replication_group.this[0].primary_endpoint_address
}

output "reader_endpoint" {
  description = "Address for reads, which may be a little old. serverless: use it with reader_port; null when AWS gives none. cluster: it spreads reads over the replicas, so without replicas use endpoint; null with cluster_mode, where the client finds the replicas itself, and for Memcached."
  type        = string
  value       = local.serverless ? try(aws_elasticache_serverless_cache.this[0].reader_endpoint[0].address, null) : local.memcached || local.sharded_engine ? null : aws_elasticache_replication_group.this[0].reader_endpoint_address
}

output "port" {
  description = "Port of the cache. Pass it to the rule of the cache in network/security-group."
  type        = number
  value       = local.serverless ? local.serverless_ports.primary : local.port
}

output "reader_port" {
  description = "Port for reads: 6380, or 11212 for Memcached, with type serverless. Open it too in network/security-group: many clients connect to both ports. For a cluster it is the same as port."
  type        = number
  value       = local.serverless ? local.serverless_ports.reader : local.port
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

output "global_id" {
  description = "ID of the global datastore, for global.id of a second call in another Region. Null without global.create."
  type        = string
  value       = one(aws_elasticache_global_replication_group.this[*].global_replication_group_id)
}

output "alarm_arns" {
  description = "Alarm key to alarm ARN, for a composite alarm. The key is <alarm>_<number of the node> for alarms of one node of a cluster. Empty when alarms are off."
  type        = map(string)
  value       = module.alarms.alarm_arns
}
