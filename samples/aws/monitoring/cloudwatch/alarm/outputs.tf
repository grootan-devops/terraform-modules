output "alarm_arns" {
  description = "Map of alarm key to CloudWatch alarm ARN. Empty when no alarms are given."
  value       = { for key, alarm in aws_cloudwatch_metric_alarm.this : key => alarm.arn }
}
