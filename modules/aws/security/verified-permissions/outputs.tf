output "policy_store_id" {
  description = "The ID of the policy store. Use it in application authorization calls."
  value       = aws_verifiedpermissions_policy_store.this.id
}

output "policy_store_arn" {
  description = "The ARN of the policy store."
  value       = aws_verifiedpermissions_policy_store.this.arn
}

output "policy_template_ids" {
  description = "Map of policy template key to policy template ID."
  value       = { for k, v in aws_verifiedpermissions_policy_template.this : k => v.policy_template_id }
}

output "static_policy_ids" {
  description = "Map of static policy key to policy ID."
  value       = { for k, v in aws_verifiedpermissions_policy.static : k => v.policy_id }
}

output "template_linked_policy_ids" {
  description = "Map of template-linked policy key to policy ID."
  value       = { for k, v in aws_verifiedpermissions_policy.template_linked : k => v.policy_id }
}
