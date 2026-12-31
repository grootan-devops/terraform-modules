output "log_source_arns" {
  description = "Label to the ARN of the delivery source. Use them as aws:SourceArn in the policy of a bucket or key."
  type        = map(string)
  value       = { for key, source in aws_cloudwatch_log_delivery_source.this : key => source.arn }
}

output "log_source_names" {
  description = "Label to the name of the delivery source."
  type        = map(string)
  value       = { for key, source in aws_cloudwatch_log_delivery_source.this : key => source.name }
}

output "log_destination_arns" {
  description = "Label to the ARN of the delivery destination. Other accounts use it as destination_arn in log_deliveries."
  type        = map(string)
  value       = { for key, destination in aws_cloudwatch_log_delivery_destination.this : key => destination.arn }
  depends_on  = [aws_cloudwatch_log_delivery_destination_policy.this]
}

output "log_delivery_ids" {
  description = "Label to the ID of the delivery."
  type        = map(string)
  value       = { for key, delivery in aws_cloudwatch_log_delivery.this : key => delivery.id }
}

output "log_delivery_arns" {
  description = "Label to the ARN of the delivery."
  type        = map(string)
  value       = { for key, delivery in aws_cloudwatch_log_delivery.this : key => delivery.arn }
}

output "metric_stream_arns" {
  description = "Label to the ARN of the metric stream."
  type        = map(string)
  value       = { for key, stream in aws_cloudwatch_metric_stream.this : key => stream.arn }
}

output "metric_stream_names" {
  description = "Label to the name of the metric stream. It is the MetricStreamName dimension of its own metrics."
  type        = map(string)
  value       = { for key, stream in aws_cloudwatch_metric_stream.this : key => stream.name }
}

output "metric_stream_role_arns" {
  description = "Label to the ARN of the role that writes to Firehose. Add it to the policy of the KMS key of the Firehose stream."
  type        = map(string)
  value       = { for key, role in module.role : key => role.arn }
}

output "alarm_arns" {
  description = "Alarm key (<stream>_publish_errors) to alarm ARN. Empty when alarms.create is false."
  type        = map(string)
  value       = module.alarms.alarm_arns
}
