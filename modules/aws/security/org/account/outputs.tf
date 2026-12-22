output "account_id" {
  description = "ID of the member account."
  value       = aws_organizations_account.this.id
  sensitive   = false
}

output "arn" {
  description = "ARN of the member account."
  value       = aws_organizations_account.this.arn
  sensitive   = false
}

output "parent_id" {
  description = "Root or OU ID the account currently sits under."
  value       = aws_organizations_account.this.parent_id
  sensitive   = false
}
