output "id" {
  description = "ID of the schedule group, which is its name. It is the dimension ScheduleGroup of the metrics."
  type        = string
  value       = aws_scheduler_schedule_group.this.id
}

output "arn" {
  description = "ARN of the schedule group. For the trust of your own role, as aws:SourceArn."
  type        = string
  value       = aws_scheduler_schedule_group.this.arn
}

output "schedule_arns" {
  description = "Label to the ARN of the schedule, for the policy of a role that changes or stops it."
  type        = map(string)
  value       = { for label, schedule in aws_scheduler_schedule.this : label => schedule.arn }
}

output "role_arn" {
  description = "Role that reaches the targets, for the policy of a target or key in another account. null without schedules."
  type        = string
  value       = length(var.schedules) > 0 ? local.role_arn : null
}

output "alarm_arns" {
  description = "Alarm key to alarm ARN, for a composite alarm. Empty when alarms are off."
  type        = map(string)
  value       = module.alarms.alarm_arns
}
