output "id" {
  description = "Name of the cluster, which is its ID in AWS."
  type        = string
  value       = aws_neptune_cluster.this.id
}

output "arn" {
  description = "ARN of the cluster. It names the cluster for the administration, not for queries: use the policy outputs for those."
  type        = string
  value       = aws_neptune_cluster.this.arn
}

output "endpoint" {
  description = "Host name of the writer, also after a failover. In a joined Region it takes no writes. Pass it to the environment variables of the app, for example in compute/lambda or compute/ecs."
  type        = string
  value       = aws_neptune_cluster.this.endpoint
  depends_on  = [aws_neptune_cluster_instance.this]
}

output "reader_endpoint" {
  description = "Host name that picks one of the readers, or the writer when there is no reader. Pass it to the environment variables of apps that only read."
  type        = string
  value       = aws_neptune_cluster.this.reader_endpoint
  depends_on  = [aws_neptune_cluster_instance.this]
}

output "custom_endpoints" {
  description = "Label to host name of each entry in endpoints. Pass it to the environment variables of an app."
  type        = map(string)
  value       = { for label, endpoint in aws_neptune_cluster_endpoint.this : label => endpoint.endpoint }
}

output "port" {
  description = "Port of the cluster. Pass it to the rule of the cluster in network/security-group."
  type        = number
  value       = aws_neptune_cluster.this.port
}

output "resource_id" {
  description = "ID of the cluster in IAM policies for queries, such as cluster-ABCD1234. For a policy of your own."
  type        = string
  value       = aws_neptune_cluster.this.cluster_resource_id
}

output "global_id" {
  description = "ID of the global database, with global.create. Pass it to global.id of the call in the other Region. Ready when the instances of this cluster are. Null without a global database."
  type        = string
  value       = one(aws_neptune_global_cluster.this[*].global_cluster_identifier)
  depends_on  = [aws_neptune_cluster_instance.this]
}

output "reader_policy_json" {
  description = "IAM policy that reads the graph. For inline_policies of security/iam/role. Null when iam_login is false."
  type        = string
  value       = local.connect_policy_json["ReadGraph"]
}

output "writer_policy_json" {
  description = "IAM policy that reads, writes and deletes in the graph. For inline_policies of security/iam/role. Null when iam_login is false."
  type        = string
  value       = local.connect_policy_json["ReadAndWriteGraph"]
}

output "loader_policy_json" {
  description = "IAM policy that starts and stops loads from S3. The cluster also needs a role in associated_roles. For inline_policies of security/iam/role. Null when iam_login is false."
  type        = string
  value       = local.connect_policy_json["LoadGraph"]
}

output "alarm_arns" {
  description = "Alarm key to alarm ARN, for a composite alarm. Empty when alarms are off."
  type        = map(string)
  value       = module.alarms.alarm_arns
}

output "analytics_arns" {
  description = "Label to ARN of each graph for analysis."
  type        = map(string)
  value       = local.analytics_arns
}

output "analytics_endpoints" {
  description = "Label to host name of each graph for analysis, with TLS on port 443. Pass it to the environment variables of the app. Ready when the private endpoint is."
  type        = map(string)
  value       = { for label, graph in var.analytics_graphs : label => "${graph.id}.${local.region}.neptune-graph.amazonaws.com" }
  depends_on  = [aws_neptunegraph_private_graph_endpoint.analytics]
}

output "analytics_reader_policy_json" {
  description = "Label to IAM policy that reads this graph for analysis, and starts it when it is a session. For inline_policies of security/iam/role."
  type        = map(string)
  value       = local.analytics_policy_json["ReadAnalyticsGraph"]
}

output "analytics_writer_policy_json" {
  description = "Label to IAM policy that reads, writes and deletes in this graph for analysis, and starts it when it is a session. For inline_policies of security/iam/role."
  type        = map(string)
  value       = local.analytics_policy_json["ReadAndWriteAnalyticsGraph"]
}

output "analytics_import_role_arn" {
  description = "Role that reads your files for an import, for --role-arn of the AWS CLI. Pass it to the key policy of the bucket key in security/kms, if that key names each role. Null without analytics_import."
  type        = string
  value       = one(module.analytics_import_role[*].arn)
}

output "analytics_import_policy_json" {
  description = "IAM policy for whoever loads files from S3 into the empty graphs in analytics_graphs, with start-import-task. For inline_policies of security/iam/role. Null without analytics_import, and when no graph has the type provisioned."
  type        = string
  value       = local.analytics_import_policy_json
}
