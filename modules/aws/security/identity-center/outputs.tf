output "name" {
  description = "Rendered governance name application-environment-name."
  value       = local.rendered_name
}

output "instance_arn" {
  description = "ARN of the IAM Identity Center instance the module wrote to: the instance_arn input, or the instance found by the lookup."
  value       = local.instance_arn
}

output "identity_store_id" {
  description = "Identity store ID of the instance when the module looked it up; null when instance_arn was passed and no lookup ran."
  value       = local.identity_store_id
}

output "permission_set_arns" {
  description = "Map of permission set key (name) to ARN, for the sets this module creates. Sets passed in existing_permission_set_arns are not included."
  value       = { for set_key, set in aws_ssoadmin_permission_set.this : set_key => set.arn }
}

output "account_assignment_ids" {
  description = "Map of assignment key to the provider ID of the assignment (principal_id, principal_type, target_id, target_type, permission_set_arn and instance_arn joined by commas)."
  value       = { for assignment_key, assignment in aws_ssoadmin_account_assignment.this : assignment_key => assignment.id }
}
