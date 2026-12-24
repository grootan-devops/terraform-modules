output "id" {
  description = "ID of the AppConfig application, for a CodePipeline action or an AWS CLI command. Apps can also use the name."
  type        = string
  value       = aws_appconfig_application.this.id
}

output "arn" {
  description = "ARN of the AppConfig application."
  type        = string
  value       = aws_appconfig_application.this.arn
}

output "environment_ids" {
  description = "Environment to its ID, for apps, CodePipeline and the AWS CLI."
  type        = map(string)
  value       = { for name, environment in aws_appconfig_environment.this : name => environment.environment_id }
}

output "profile_ids" {
  description = "Profile to its ID, for apps, CodePipeline and the AWS CLI."
  type        = map(string)
  value       = { for name, profile in aws_appconfig_configuration_profile.this : name => profile.configuration_profile_id }
}

output "strategy_ids" {
  description = "Key of strategies to the ID in AWS, for other applications, which pass it as a strategy of their own pipeline."
  type        = map(string)
  value       = { for name, strategy in aws_appconfig_deployment_strategy.this : name => strategy.id }
}

output "reader_policy_json" {
  description = "Environment to the IAM policy that reads all configurations of this environment only. For inline_policies of security/iam/role: reader_policy_json[\"prod\"]."
  type        = map(string)
  value       = { for name, policy in local.reader_policies : name => jsonencode(policy) }
}

output "retrieval_role_arn" {
  description = "ARN of the role that reads S3, parameters and secrets, for the policy of a bucket or key. null when every profile is hosted."
  type        = string
  value       = local.retrieval_needed ? local.role_arns.retrieval : null
}
