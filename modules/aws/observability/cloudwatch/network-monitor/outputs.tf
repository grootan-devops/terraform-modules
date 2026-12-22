output "id" {
  description = "Monitor ID as the provider reports it."
  value       = aws_networkmonitor_monitor.this.id
}

output "arn" {
  description = "Monitor ARN."
  value       = aws_networkmonitor_monitor.this.arn
}

output "name" {
  description = "Rendered monitor name, application-environment-name."
  value       = aws_networkmonitor_monitor.this.monitor_name
}

output "probe_ids" {
  description = "Probe ID per probes key, as the provider reports it."
  value       = { for key, probe in aws_networkmonitor_probe.this : key => probe.probe_id }
}
