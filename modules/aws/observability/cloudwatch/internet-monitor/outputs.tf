output "id" {
  description = "Monitor name (the provider ID)."
  value       = aws_internetmonitor_monitor.this.id
}

output "arn" {
  description = "Monitor ARN."
  value       = aws_internetmonitor_monitor.this.arn
}

output "name" {
  description = "Rendered monitor name, application-environment-name."
  value       = aws_internetmonitor_monitor.this.monitor_name
}
