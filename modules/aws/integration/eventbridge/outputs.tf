output "event_rules" {
  description = "Map of created EventBridge rules containing their ARNs."
  value = {
    for k, v in aws_cloudwatch_event_rule.this : k => {
      arn = v.arn
    }
  }
}

output "bus_arn" {
  description = "The ARN of the EventBridge bus."
  value       = var.create_bus ? aws_cloudwatch_event_bus.this[0].arn : null
}

output "bus_name" {
  description = "The name of the EventBridge bus."
  value       = local.bus_name
}

output "log_group_arn" {
  description = "ARN of the log group created when cloudwatch_logs is set, or null. Use it to scope the caller's CloudWatch Logs resource policy."
  value       = var.cloudwatch_logs != null ? aws_cloudwatch_log_group.this[0].arn : null
}

output "archive_arns" {
  description = "Map of archive key to event archive ARN."
  value       = { for k, v in aws_cloudwatch_event_archive.this : k => v.arn }
}

output "schedule_arns" {
  description = "Map of schedule key to EventBridge Scheduler schedule ARN."
  value       = { for k, v in aws_scheduler_schedule.this : k => v.arn }
}
