output "id" {
  description = "App monitor ID (the app monitor name, as the provider reports it). This is the app_monitor_id the RUM snippet uses."
  value       = aws_rum_app_monitor.this.id
}

output "arn" {
  description = "App monitor ARN."
  value       = aws_rum_app_monitor.this.arn
}

output "name" {
  description = "Rendered app monitor name, application-environment-name."
  value       = aws_rum_app_monitor.this.name
}
