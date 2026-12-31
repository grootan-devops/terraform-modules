output "id" {
  description = "ID of the collection, which is also in its address."
  type        = string
  value       = aws_opensearchserverless_collection.this.id
}

output "arn" {
  description = "ARN of the collection, for destination.opensearch_serverless of analytics/firehose, sink.collection of analytics/opensearch/ingestion and store.opensearch_serverless of ai/knowledge-base. It is ready before the policies, so that a role in writer_arns can use it."
  type        = string
  value       = aws_opensearchserverless_collection.this.arn
}

output "name" {
  description = "Name of the collection, for sink.collection of analytics/opensearch/ingestion."
  type        = string
  value       = aws_opensearchserverless_collection.this.name
}

output "endpoint" {
  description = "Address of the collection, https://..., for apps, analytics/firehose and analytics/opensearch/ingestion. It is ready before the network and the rights, so that a role in writer_arns can use it."
  type        = string
  value       = aws_opensearchserverless_collection.this.collection_endpoint
}

output "dashboards_url" {
  description = "Address of OpenSearch Dashboards. It answers only with network.dashboards = true."
  type        = string
  value       = aws_opensearchserverless_collection.this.dashboard_endpoint
}

output "group_name" {
  description = "Name of the group with the compute units, for existing_group of another call."
  type        = string
  value       = local.group_name
}

output "index_names" {
  description = "Name of each index to the same name, only when the index exists. Pass one to store.opensearch_serverless.index_name of ai/knowledge-base, and the knowledge base waits for its index."
  type        = map(string)
  value       = { for name, index in aws_cloudcontrolapi_resource.index : name => name }
}

output "user_policy_json" {
  description = "IAM policy that each role in reader_arns, writer_arns and admin_arns also needs. What it may do is decided by the three inputs. Attach it with inline_policies of security/iam/role."
  type        = string
  value       = local.user_policy_json
}

output "alarm_arns" {
  description = "Alarm key to alarm ARN, for a composite alarm. Empty when alarms are off."
  type        = map(string)
  value       = module.alarms.alarm_arns
}
