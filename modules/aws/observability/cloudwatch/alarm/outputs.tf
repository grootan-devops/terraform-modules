output "alarm_arns" {
  description = "ARN of each alarm by key, of alarms and composite_alarms together."
  value = merge(
    { for key, alarm in aws_cloudwatch_metric_alarm.this : key => alarm.arn },
    { for key, alarm in aws_cloudwatch_composite_alarm.this : key => alarm.arn },
  )
}

output "alarm_names" {
  description = "Name of each alarm by key, of alarms and composite_alarms together. Pass one to other_alarms of another call."
  value = merge(
    { for key, alarm in aws_cloudwatch_metric_alarm.this : key => alarm.alarm_name },
    { for key, alarm in aws_cloudwatch_composite_alarm.this : key => alarm.alarm_name },
  )
}
