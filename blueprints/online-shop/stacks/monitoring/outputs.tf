output "dashboard_name" {
  description = "Dashboard with the whole shop on one page."
  type        = string
  value       = module.dashboard.dashboard_names["overview"]
}

output "outage_alarm_arn" {
  description = "Alarm for the person on duty: the shop is down. Null without alarms."
  type        = string
  value       = var.alarms ? module.outage[0].alarm_arns["down"] : null
}

output "failure_test_id" {
  description = "Test that takes one zone away. Only a person starts it. Null without check_resilience."
  type        = string
  value       = var.check_resilience ? module.resilience[0].failure_test_ids["lose-a-zone"] : null
}
