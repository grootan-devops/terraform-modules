output "policy_id" {
  description = "SCP ID (p-xxxxxxxx). Pass it to aws_organizations_policy_attachment in other stacks if needed."
  value       = aws_organizations_policy.this.id
}

output "policy_arn" {
  description = "SCP ARN."
  value       = aws_organizations_policy.this.arn
}

output "attachment_ids" {
  description = "Map of target name to attachment ID. Empty when targets is empty."
  value       = { for k, a in aws_organizations_policy_attachment.this : k => a.id }
}
