output "id" {
  description = "ID of the policy store. The app sends it with every question."
  type        = string
  value       = local.store_id
}

output "arn" {
  description = "ARN of the policy store. Use it in the policy of the role that the app runs with."
  type        = string
  value       = "arn:${data.aws_partition.current.partition}:verifiedpermissions::${data.aws_caller_identity.current.account_id}:policy-store/${local.store_id}"
}

output "policy_template_ids" {
  description = "ID of each policy_templates entry, by key. An app that adds grants while it runs needs it."
  type        = map(string)
  value       = { for key, template in aws_verifiedpermissions_policy_template.this : key => template.policy_template_id }
}
