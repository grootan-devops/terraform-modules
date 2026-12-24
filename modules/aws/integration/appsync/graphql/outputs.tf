output "id" {
  description = "ID of the API. Needed to make an API key by hand, and by the AWS CLI."
  type        = string
  value       = aws_appsync_graphql_api.this.id
}

output "arn" {
  description = "ARN of the API. For network/waf (association_arns) and the policies of callers."
  type        = string
  value       = aws_appsync_graphql_api.this.arn
}

output "ready_arn" {
  description = "ARN of the API, when all its resolvers exist. For merged_api.sources of another call and for security/ram."
  type        = string
  value       = aws_appsync_graphql_api.this.arn
  depends_on  = [aws_appsync_resolver.this]
}

output "url" {
  description = "HTTPS address for queries and mutations. For the configuration of the app."
  type        = string
  value       = lookup(aws_appsync_graphql_api.this.uris, "GRAPHQL", null)
}

output "realtime_url" {
  description = "WebSocket address for subscriptions. For the configuration of the app."
  type        = string
  value       = lookup(aws_appsync_graphql_api.this.uris, "REALTIME", null)
}

output "domain_target" {
  description = "CloudFront name for the DNS record of your domain. Null without domain."
  type        = string
  value       = one(aws_appsync_domain_name.this[*].appsync_domain_name)
}

output "domain_zone_id" {
  description = "Zone ID of domain_target, for an alias record in Route 53. Null without domain."
  type        = string
  value       = one(aws_appsync_domain_name.this[*].hosted_zone_id)
}

output "invoke_policy_json" {
  description = "IAM policy that lets a role call every field of this API. For inline_policies of security/iam/role. Needs the type iam in authentication."
  type        = string
  value       = local.invoke_policy_json
}

output "data_source_role_arns" {
  description = "Label of each data source to the ARN of its role. For the policy of a table, function, domain or key in another account. Without none and unsigned http."
  type        = map(string)
  value       = local.source_role_arns
}

output "alarm_arns" {
  description = "Alarm key to alarm ARN, for a composite alarm. Empty when alarms are off."
  type        = map(string)
  value       = module.alarms.alarm_arns
}
