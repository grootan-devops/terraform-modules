output "user_pool_id" {
  description = "ID of the user pool."
  value       = aws_cognito_user_pool.this.id
}

output "user_pool_arn" {
  description = "ARN of the user pool. Use it in IAM policies and as the source of Lambda triggers."
  value       = aws_cognito_user_pool.this.arn
}

output "user_pool_endpoint" {
  description = "Endpoint of the user pool (cognito-idp.<region>.amazonaws.com/<pool id>)."
  value       = aws_cognito_user_pool.this.endpoint
}

output "domain" {
  description = "Domain of the hosted UI (the prefix or custom domain), or null when no domain is set."
  value       = try(aws_cognito_user_pool_domain.this["this"].domain, null)
}

output "client_ids" {
  description = "Map of client key to app client ID."
  value       = { for key, client in aws_cognito_user_pool_client.this : key => client.id }
}

output "group_names" {
  description = "Names of the user groups."
  value       = keys(aws_cognito_user_group.this)
}

output "identity_pool_ids" {
  description = "Map of identity pool key to identity pool ID."
  value       = { for key, pool in aws_cognito_identity_pool.this : key => pool.id }
}

output "identity_pool_arns" {
  description = "Map of identity pool key to identity pool ARN."
  value       = { for key, pool in aws_cognito_identity_pool.this : key => pool.arn }
}

output "log_group_name" {
  description = "Name of the CloudWatch log group that receives user pool logs, or null when logging is off."
  value       = try(aws_cloudwatch_log_group.this["this"].name, null)
}

output "kms_key_arn" {
  description = "ARN of the customer managed KMS key, read back from the key data source."
  value       = data.aws_kms_key.this.arn
}
