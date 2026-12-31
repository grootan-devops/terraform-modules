output "alarm_arns" {
  description = "ARN of each alarm by key, of alarms, log_alarms and composite_alarms together."
  value = merge(
    { for key, alarm in aws_cloudwatch_metric_alarm.this : key => alarm.arn },
    { for key, alarm in aws_cloudcontrolapi_resource.log_alarm : key => jsondecode(alarm.properties).Arn },
    { for key, alarm in aws_cloudwatch_composite_alarm.this : key => alarm.arn },
  )
}

output "alarm_names" {
  description = "Name of each alarm by key, of alarms, log_alarms and composite_alarms together. Pass one to other_alarms of another call."
  value = merge(
    { for key, alarm in aws_cloudwatch_metric_alarm.this : key => alarm.alarm_name },
    local.log_alarm_names,
    { for key, alarm in aws_cloudwatch_composite_alarm.this : key => alarm.alarm_name },
  )
}
