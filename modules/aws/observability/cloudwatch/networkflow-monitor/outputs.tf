output "id" {
  description = "Monitor name (the provider reports the monitor by name)."
  value       = aws_networkflowmonitor_monitor.this.monitor_name
}

output "arn" {
  description = "Monitor ARN."
  value       = aws_networkflowmonitor_monitor.this.monitor_arn
}

output "name" {
  description = "Rendered monitor name, application-environment-name."
  value       = aws_networkflowmonitor_monitor.this.monitor_name
}
