output "id" {
  description = "Group ID, which is the group name. Pass it to groups of security/iam/user."
  type        = string
  value       = aws_iam_group.this.id
}

output "arn" {
  description = "Group ARN."
  type        = string
  value       = aws_iam_group.this.arn
}
