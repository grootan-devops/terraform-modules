output "id" {
  description = "ID of the user pool, such as us-east-1_AbCdEf123. For integration/appsync/graphql, analytics/opensearch/domain and the SDK of the app."
  type        = string
  value       = aws_cognito_user_pool.this.id
}

output "arn" {
  description = "ARN of the user pool. For network/load-balancer, network/waf (association_arns) and security/verified-permissions."
  type        = string
  value       = aws_cognito_user_pool.this.arn
}

output "issuer_url" {
  description = "Address that signs the tokens. For the JWT authorizer of integration/api-gateway/http, and with /.well-known/openid-configuration for ai/agentcore/agent."
  type        = string
  value       = "https://${aws_cognito_user_pool.this.endpoint}"
}

output "client_ids" {
  description = "Label to ID of each client. For the app, network/load-balancer and the audience of integration/api-gateway/http."
  type        = map(string)
  value       = local.client_ids
}

output "sign_in_domain" {
  description = "Your own domain, or else the prefix, for domain of login in network/load-balancer. Null without domain."
  type        = string
  value       = try(aws_cognito_user_pool_domain.this["custom"].domain, aws_cognito_user_pool_domain.this["prefix"].domain, null)
}

output "custom_domain_target" {
  description = "CloudFront name and zone_id for the alias record of your own domain in Route 53. Null without domain.custom."
  type        = object({ name = string, zone_id = string })
  value = try({
    name    = aws_cognito_user_pool_domain.this["custom"].cloudfront_distribution
    zone_id = aws_cognito_user_pool_domain.this["custom"].cloudfront_distribution_zone_id
  }, null)
}

output "identity_pool_id" {
  description = "ID of the identity pool, for analytics/opensearch/domain, observability/cloudwatch/website-monitoring and the SDK of the app. Null without identity_pool."
  type        = string
  value       = one(aws_cognito_identity_pool.this[*].id)
}

output "role_arns" {
  description = "ARN of each role of the identity pool: signed-in, guest and group-<name>. For the policies of buckets and keys."
  type        = map(string)
  value       = { for key, role in aws_iam_role.this : key => role.arn }
}

output "alarm_arns" {
  description = "Alarm key to alarm ARN, for a composite alarm. Empty when alarms are off."
  type        = map(string)
  value       = module.alarms.alarm_arns
}
