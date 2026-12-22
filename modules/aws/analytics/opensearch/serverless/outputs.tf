output "id" {
  description = "Collection ID."
  value       = aws_opensearchserverless_collection.this.id
}

output "arn" {
  description = "Collection ARN (arn:<partition>:aoss:<region>:<account>:collection/<id>)."
  value       = aws_opensearchserverless_collection.this.arn
}

output "name" {
  description = "Collection name, <application>-<environment>-<name>."
  value       = aws_opensearchserverless_collection.this.name
}

output "kms_key_arn" {
  description = "ARN of the caller's KMS key that encrypts the collection, read back from the key. Never null."
  value       = data.aws_kms_key.this.arn
}

output "endpoint" {
  description = "Collection endpoint for OpenSearch API calls."
  value       = aws_opensearchserverless_collection.this.collection_endpoint
}

output "dashboard_endpoint" {
  description = "OpenSearch Dashboards endpoint. It exists even when network.dashboards = false, but is then not reachable."
  value       = aws_opensearchserverless_collection.this.dashboard_endpoint
}

output "collection_group_name" {
  description = "Name of the owned or referenced NextGen collection group."
  value       = local.collection_group.name
}

output "network_policy_name" {
  description = "Name of the network security policy, <rendered>-net."
  value       = aws_opensearchserverless_security_policy.network.name
}

output "access_policy_name" {
  description = "Name of the data access policy, <rendered>-data. Null when reader_arns, writer_arns and admin_arns are all empty."
  value       = one([for policy in aws_opensearchserverless_access_policy.data : policy.name])
}

output "data_plane_policy_json" {
  description = "Identity policy JSON each principal needs besides the data access grant: aoss:APIAccessAll on the collection, plus aoss:DashboardsAccessAll on dashboards/default when network.dashboards = true. Attach it to the roles yourself; the module attaches nothing."
  value       = local.data_plane_policy_json
}

output "alarm_arns" {
  description = "Map of alarm key to alarm ARN. Empty when alarms are off."
  value       = module.alarms.alarm_arns
}
