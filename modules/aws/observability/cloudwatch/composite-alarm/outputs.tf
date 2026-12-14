output "alarm_arns" {
  description = "Map of alarm key to composite alarm ARN. Empty when alarms is empty."
  value = {
    for key, alarm in aws_cloudwatch_composite_alarm.this : key => alarm.arn
  }
}

output "alarm_names" {
  description = "Map of alarm key to composite alarm name (<application>-<environment>-<name>-<key>), read from the resource so a consumer gets a dependency on it. Empty when alarms is empty."
  value = {
    for key, alarm in aws_cloudwatch_composite_alarm.this : key => alarm.alarm_name
  }
}
