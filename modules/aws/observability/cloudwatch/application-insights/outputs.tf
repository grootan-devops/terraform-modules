output "arn" {
  description = "ARN of the Application Insights application."
  value       = aws_applicationinsights_application.this.arn
}

output "id" {
  description = "Resource group name the application is built from (the provider sets the ID to it)."
  value       = aws_applicationinsights_application.this.id
}

output "name" {
  description = "Resource group name, the same value as id."
  value       = var.resource_group_name
}
