output "id" {
  description = "ID of the stream. AWS uses the ARN for it."
  type        = string
  value       = aws_kinesis_firehose_delivery_stream.this.arn
}

output "arn" {
  description = "ARN of the stream, for the services that send to it: integration/sns, integration/ses/sending, integration/eventbridge/pipe and rules, integration/api-gateway/rest, network/waf, network/vpc and observability/cloudwatch."
  type        = string
  value       = aws_kinesis_firehose_delivery_stream.this.arn
}

output "name" {
  description = "Name of the stream, for an app that calls PutRecord."
  type        = string
  value       = aws_kinesis_firehose_delivery_stream.this.name
}

output "role_arn" {
  description = "ARN of the role that delivers. A bucket, key, domain or Lake Formation grant that names roles must allow it."
  type        = string
  value       = local.delivery_role_arn
}

output "producer_policy_json" {
  description = "IAM policy for a role that sends records. Attach it with inline_policies of security/iam/role. Null when the stream reads from Kinesis or Kafka."
  type        = string
  value       = local.direct_put ? jsonencode({ Version = "2012-10-17", Statement = local.producer_statements }) : null
}

output "log_group_name" {
  description = "Name of the log group with failed deliveries, for example to leave it out of an account-wide subscription. Null while error_logs is off."
  type        = string
  value       = var.error_logs.create ? local.log_group_name : null
}

output "alarm_arns" {
  description = "Alarm key to alarm ARN, for a composite alarm. Empty when alarms are off."
  type        = map(string)
  value       = module.alarms.alarm_arns
}
