output "application_id" {
  description = "AppConfig application ID."
  value       = aws_appconfig_application.this.id
}

output "application_arn" {
  description = "AppConfig application ARN."
  value       = aws_appconfig_application.this.arn
}

output "environment_ids" {
  description = "Map of AppConfig environment name to environment ID."
  value       = { for key, e in aws_appconfig_environment.this : key => e.environment_id }
}

output "profile_ids" {
  description = "Map of profile name to configuration profile ID."
  value       = { for key, p in aws_appconfig_configuration_profile.this : key => p.configuration_profile_id }
}

output "hosted_version_numbers" {
  description = "Map of hosted profile name to the version number Terraform created."
  value       = { for key, v in aws_appconfig_hosted_configuration_version.this : key => v.version_number }
}

output "strategy_ids" {
  description = "Map of custom strategy key to the strategy ID."
  value       = { for key, s in aws_appconfig_deployment_strategy.this : key => s.id }
}

output "deployment_numbers" {
  description = "Map of deployment key to the deployment number."
  value       = { for key, d in aws_appconfig_deployment.this : key => d.deployment_number }
}

output "kms_key_arn" {
  description = "ARN of the customer managed KMS key read back from the key. Never null."
  value       = data.aws_kms_key.this.arn
}
