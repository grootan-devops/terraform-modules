output "id" {
  description = "ID of the security group. Pass it to the security group inputs of other modules and to the rules of other groups."
  type        = string
  value       = aws_security_group.this.id
  depends_on  = [aws_vpc_security_group_vpc_association.this]
}

output "arn" {
  description = "ARN of the security group. Pass it to security/ram to share the group."
  type        = string
  value       = aws_security_group.this.arn
}
