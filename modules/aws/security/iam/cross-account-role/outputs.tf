output "id" {
  description = "Name of the role."
  value       = aws_iam_role.this.id
}

output "arn" {
  description = "ARN of the role. Give it to the trusted account's principals or to a stack that assumes it."
  value       = aws_iam_role.this.arn
}

output "name" {
  description = "Rendered name <application>-<environment>-<name>, or the truncated role name above 64 characters."
  value       = aws_iam_role.this.name
}
