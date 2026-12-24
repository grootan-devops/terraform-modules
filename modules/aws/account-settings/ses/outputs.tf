output "alarm_arns" {
  description = "Alarm key to alarm ARN, for a composite alarm. Empty while alarms.create is false."
  type        = map(string)
  value       = module.alarms.alarm_arns
}
