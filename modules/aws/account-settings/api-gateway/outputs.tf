output "role_arn" {
  description = "Role that writes the logs, when API Gateway is ready to use it. For role of a call in another Region."
  type        = string
  value       = aws_api_gateway_account.this.cloudwatch_role_arn
}
