output "id" {
  description = "ID of the domain, <account>/<name>."
  type        = string
  value       = aws_opensearch_domain.this.domain_id
}

output "arn" {
  description = "ARN of the domain, for destination.opensearch.domain_arn of analytics/firehose, store.opensearch of ai/knowledge-base, data_sources of integration/appsync and connections of another domain."
  type        = string
  value       = aws_opensearch_domain.this.arn
}

output "name" {
  description = "Name of the domain."
  type        = string
  value       = aws_opensearch_domain.this.domain_name
}

output "endpoint" {
  description = "Host name of the domain without https://, for the settings of apps, store.opensearch.endpoint of ai/knowledge-base, and the CNAME record of custom_domain."
  type        = string
  value       = var.ip_type == "dualstack" ? aws_opensearch_domain.this.endpoint_v2 : aws_opensearch_domain.this.endpoint
}

output "dashboard_url" {
  description = "Address of the dashboards. In a VPC it opens only from networks that the security groups let in. With saml it is never the dualstack address, because SAML does not work there."
  type        = string
  value       = "https://${var.custom_domain != null ? "${var.custom_domain.name}/_dashboards" : var.ip_type == "dualstack" && var.saml == null ? aws_opensearch_domain.this.dashboard_endpoint_v2 : aws_opensearch_domain.this.dashboard_endpoint}"
}

output "reader_policy_json" {
  description = "IAM policy for a role of this account that reads and searches. Attach it with inline_policies of security/iam/role, and map the role inside OpenSearch."
  type        = string
  value       = local.access_policy_json.read
}

output "writer_policy_json" {
  description = "IAM policy for a role of this account that reads and writes. Attach it with inline_policies of security/iam/role, and map the role inside OpenSearch."
  type        = string
  value       = local.access_policy_json.write
}

output "vpc_endpoint_addresses" {
  description = "Label of each entry of vpc_endpoints to its host name, for the apps in that VPC."
  type        = map(string)
  value       = { for label, endpoint in aws_opensearch_vpc_endpoint.this : label => endpoint.endpoint }
}

output "connection_ids" {
  description = "Label of each connection to its ID, for accept_connections of the other domain."
  type        = map(string)
  value       = { for label, connection in aws_opensearch_outbound_connection.this : label => connection.id }
}

output "package_paths" {
  description = "Label of each package to the path that you name in the settings of an index, such as analyzers/F111111111."
  type        = map(string)
  value       = { for label, package in aws_opensearch_package_association.this : label => package.reference_path }
}

output "log_group_arns" {
  description = "Type of each log to the ARN of its log group, for subscriptions. Empty when logs are off."
  type        = map(string)
  value       = { for type, group in module.logs : type => group.arn }
}

output "alarm_arns" {
  description = "Alarm key to alarm ARN, for a composite alarm. Empty when alarms are off."
  type        = map(string)
  value       = module.alarms.alarm_arns
}

output "alert_rule_arns" {
  description = "Label of each alert to the ARN of its EventBridge rule. Use it in the policy of the SNS topic."
  type        = map(string)
  value       = { for label, rule in aws_cloudwatch_event_rule.alert : label => rule.arn }
}
