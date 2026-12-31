output "internet_monitor_arns" {
  description = "ARN of each internet monitor, by its label."
  type        = map(string)
  value       = { for key, monitor in aws_internetmonitor_monitor.this : key => monitor.arn }
}

output "internet_monitor_names" {
  description = "Name of each internet monitor, by its label. It is the MonitorName dimension of its metrics."
  type        = map(string)
  value       = { for key, monitor in aws_internetmonitor_monitor.this : key => monitor.monitor_name }
}

output "internet_monitor_log_group_names" {
  description = "Name of each log group of the internet monitors, by <monitor label>/<level>, such as web/byCity."
  type        = map(string)
  value       = { for key, group in module.internet_monitor_log_group : key => group.name }
}

output "probe_monitor_arns" {
  description = "ARN of each probe monitor, by its label."
  type        = map(string)
  value       = { for key, monitor in aws_networkmonitor_monitor.this : key => monitor.arn }
}

output "probe_monitor_names" {
  description = "Name of each probe monitor, by its label."
  type        = map(string)
  value       = { for key, monitor in aws_networkmonitor_monitor.this : key => monitor.monitor_name }
}

output "probe_ids" {
  description = "ID of each probe, by <monitor label>/<probe label>."
  type        = map(string)
  value       = { for key, probe in aws_networkmonitor_probe.this : key => probe.probe_id }
}

output "flow_scope_arn" {
  description = "ARN of the flow scope, created or given. Pass it as flow_scope.existing.arn to the other calls in the same account and Region. null without a scope."
  type        = string
  value       = local.flow_scope_arn
}

output "flow_monitor_arns" {
  description = "ARN of each flow monitor, by its label."
  type        = map(string)
  value       = { for key, monitor in aws_networkflowmonitor_monitor.this : key => monitor.monitor_arn }
}

output "flow_monitor_names" {
  description = "Name of each flow monitor, by its label. It is the MonitorName dimension of its metrics."
  type        = map(string)
  value       = { for key, monitor in aws_networkflowmonitor_monitor.this : key => monitor.monitor_name }
}

output "alarm_arns" {
  description = "Alarm key to alarm ARN. Empty when alarms.create is false."
  type        = map(string)
  value       = module.alarms.alarm_arns
}
