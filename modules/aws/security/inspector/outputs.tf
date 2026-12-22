output "id" {
  description = "ID of the Inspector enabler (sorted account IDs and resource types, as the provider builds it). null when enabler.create = false."
  value       = one(aws_inspector2_enabler.this[*].id)
}

output "name" {
  description = "Rendered name <application>-<environment>-<name>. Prefix of every filter name."
  value       = local.rendered_name
}

output "enabled_resource_types" {
  description = "Map of account ID to the set of resource types this instance enables. An echo of enabler.account_ids x enabler.resource_types, not a read of AWS state (the enabler has no read-back attribute). {} when enabler.create = false."
  value       = var.enabler.create ? { for id in aws_inspector2_enabler.this[0].account_ids : id => aws_inspector2_enabler.this[0].resource_types } : {}
}

output "delegated_admin_relationship_status" {
  description = "Relationship status of the delegated administrator account. null when organization.delegated_admin_account_id is not set."
  value       = one(aws_inspector2_delegated_admin_account.this[*].relationship_status)
}

output "member_relationship_status" {
  description = "Map of member account ID to its relationship status with this delegated administrator. {} when organization.member_account_ids is empty."
  value       = { for id, member in aws_inspector2_member_association.this : id => member.relationship_status }
}

output "organization_max_account_limit_reached" {
  description = "Whether the organization configuration reached the maximum account limit. null when organization.auto_enable is not set."
  value       = one(aws_inspector2_organization_configuration.this[*].max_account_limit_reached)
}

output "filter_arns" {
  description = "Map of filter key to filter ARN. {} when filters is empty."
  value       = { for key, filter in aws_inspector2_filter.this : key => filter.arn }
}
