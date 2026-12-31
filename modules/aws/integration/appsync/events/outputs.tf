output "id" {
  description = "ID of the API. Needed to make an API key by hand, and by the AWS CLI."
  type        = string
  value       = aws_appsync_api.this.api_id
}

output "arn" {
  description = "ARN of the API. For network/waf (association_arns) and the policies of callers."
  type        = string
  value       = aws_appsync_api.this.api_arn
}

output "http_host" {
  description = "Host for publishing over HTTPS. Events go to https://<host>/event. For the configuration of the app."
  type        = string
  value       = lookup(aws_appsync_api.this.dns, "HTTP", null)
}

output "realtime_host" {
  description = "Host for the WebSocket, wss://<host>/event/realtime. For the configuration of the app."
  type        = string
  value       = lookup(aws_appsync_api.this.dns, "REALTIME", null)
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

output "publish_policy_json" {
  description = "IAM policy that lets a role publish to every channel. For inline_policies of security/iam/role. Needs the type iam."
  type        = string
  value       = local.publish_policy_json
}

output "subscribe_policy_json" {
  description = "IAM policy that lets a role connect and subscribe to every channel. For inline_policies of security/iam/role. Needs the type iam."
  type        = string
  value       = local.subscribe_policy_json
}

output "data_source_role_arns" {
  description = "Label of each data source to the ARN of its role. For the policy of a table, function, domain or key in another account. Without unsigned http."
  type        = map(string)
  value       = local.source_role_arns
}

output "alarm_arns" {
  description = "Alarm key to alarm ARN, for a composite alarm. Empty when alarms are off."
  type        = map(string)
  value       = module.alarms.alarm_arns
}
