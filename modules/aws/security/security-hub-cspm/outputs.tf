output "id" {
  description = "ID of the Security Hub CSPM account resource (the AWS account ID)."
  value       = aws_securityhub_account.this.id
}

output "arn" {
  description = "ARN of the Security Hub CSPM hub in this account and Region."
  value       = aws_securityhub_account.this.arn
}

output "name" {
  description = "Rendered governance name application-environment-name."
  value       = local.rendered_name
}

output "standards_subscription_arns" {
  description = "Map of standards ARN to subscription ARN."
  value       = { for standards_arn, subscription in aws_securityhub_standards_subscription.this : standards_arn => subscription.arn }
}

output "control_override_ids" {
  description = "Map of standards control ARN to the adopted control's ID. Empty when no override is set."
  value       = { for control_arn, control in aws_securityhub_standards_control.this : control_arn => control.id }
}

output "organization_admin_account_id" {
  description = "Delegated administrator account ID designated by this module, or null."
  value       = one(aws_securityhub_organization_admin_account.this[*].admin_account_id)
}

output "organization_configuration_type" {
  description = "Organization configuration type (LOCAL or CENTRAL) set by this module, or null."
  value       = var.organization.configuration != null ? var.organization.configuration.configuration_type : null
}

output "finding_aggregator_arn" {
  description = "ARN of the finding aggregator, or null."
  value       = one(aws_securityhub_finding_aggregator.this[*].arn)
}

output "configuration_policy_ids" {
  description = "Map of configuration policy key (name) to policy UUID."
  value       = local.configuration_policy_ids
}

output "configuration_policy_arns" {
  description = "Map of configuration policy key (name) to policy ARN."
  value       = { for policy_key, policy in aws_securityhub_configuration_policy.this : policy_key => policy.arn }
}

output "member_ids" {
  description = "Map of member account ID to the member resource ID. Emails are not output."
  value       = { for account_id, member in aws_securityhub_member.this : account_id => member.id }
}
