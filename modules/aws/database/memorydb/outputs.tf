output "id" {
  description = "Cluster name (the provider ID equals the name)."
  value       = aws_memorydb_cluster.this.id
}

output "arn" {
  description = "Cluster ARN."
  value       = aws_memorydb_cluster.this.arn
}

output "name" {
  description = "Cluster name as rendered by the module: <application>-<environment>-<name>, hash-truncated to 40 characters when longer."
  value       = local.id
}

output "kms_key_arn" {
  description = "ARN of the caller's KMS key, read back by the inline key check. Never null."
  value       = data.aws_kms_key.this.arn
}

output "endpoint" {
  description = "Cluster configuration endpoint address (TLS required). Clients discover shards and replicas through it. Unknown until apply."
  value       = aws_memorydb_cluster.this.cluster_endpoint[0].address
}

output "port" {
  description = "Port clients connect to (6379)."
  value       = aws_memorydb_cluster.this.port
}

output "security_group_id" {
  description = "ID of the module-owned security group. Client security groups need egress on TCP 6379 to it."
  value       = aws_security_group.this.id
}

output "subnet_group_name" {
  description = "Name of the module-owned subnet group."
  value       = aws_memorydb_subnet_group.this.name
}

output "parameter_group_name" {
  description = "Name of the module-owned parameter group."
  value       = aws_memorydb_parameter_group.this.name
}

output "acl_name" {
  description = "Name of the ACL attached to the cluster: the module-created ACL, or access.acl_name."
  value       = local.acl_name
}

output "user_arns" {
  description = "Map of access.users key to MemoryDB user ARN. Empty when the module creates no user."
  value       = { for key, user in aws_memorydb_user.this : key => user.arn }
}

output "connect_policy_json" {
  description = "IAM policy document granting memorydb:Connect on this cluster and each module-created IAM user. Attach it to the client roles. Null when the module creates no user."
  value       = local.connect_policy_json
}

output "alarm_arns" {
  description = "Map of alarm key (<kind>_<shard>_<node>) to alarm ARN. Empty when alarms.create is false."
  value       = module.alarm.alarm_arns
}
