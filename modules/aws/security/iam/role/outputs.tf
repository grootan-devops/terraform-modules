output "arn" {
  description = "Role ARN, including the path."
  value       = aws_iam_role.this.arn
}

output "name" {
  description = "Role name as created: application-environment-name, truncated to 58 characters plus - and a 5-character hash when longer than 64."
  value       = aws_iam_role.this.name
}

output "id" {
  description = "Role ID (equals the role name)."
  value       = aws_iam_role.this.id
}

output "unique_id" {
  description = "Stable unique ID of the role (AROA...). Changes when the role is recreated."
  value       = aws_iam_role.this.unique_id
}
