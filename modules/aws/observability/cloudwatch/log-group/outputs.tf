output "id" {
  description = "Log group ID (equals its name)."
  value       = aws_cloudwatch_log_group.this.id
}

output "arn" {
  description = "Log group ARN without the :* suffix. IAM statements for logs:PutLogEvents append :* themselves."
  value       = aws_cloudwatch_log_group.this.arn
}

output "name" {
  description = "Log group name."
  value       = aws_cloudwatch_log_group.this.name
}

output "kms_key_arn" {
  description = "ARN of the caller's KMS key, read back from the log group."
  value       = aws_cloudwatch_log_group.this.kms_key_id
}

output "log_stream_arns" {
  description = "Map of pre-created log stream name to ARN. Empty when log_streams is empty."
  value       = { for stream, resource in aws_cloudwatch_log_stream.this : stream => resource.arn }
}

output "metric_filter_names" {
  description = "Map of metric_filters key to metric filter name. Empty when metric_filters is empty."
  value       = { for key, resource in aws_cloudwatch_log_metric_filter.this : key => resource.name }
}

output "subscription_filter_names" {
  description = "Map of subscription_filters key to subscription filter name. Empty when subscription_filters is empty."
  value       = { for key, resource in aws_cloudwatch_log_subscription_filter.this : key => resource.name }
}

output "anomaly_detector_arn" {
  description = "Anomaly detector ARN. Null when anomaly_detector.create is false."
  value       = one(aws_cloudwatch_log_anomaly_detector.this[*].arn)
}

output "scheduled_query_arns" {
  description = "Map of scheduled_queries key to ARN, for example for an EventBridge rule on its results. Empty when scheduled_queries is empty."
  value       = { for key, query in aws_cloudcontrolapi_resource.scheduled_query : key => query.id }
}

output "alarm_arns" {
  description = "Alarm key to alarm ARN. Empty when alarms.create is false."
  value       = module.alarms.alarm_arns
}
