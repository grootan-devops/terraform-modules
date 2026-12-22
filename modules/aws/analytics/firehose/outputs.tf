output "id" {
  description = "Stream ID, which is the stream ARN."
  value       = aws_kinesis_firehose_delivery_stream.this.id
}

output "arn" {
  description = "Stream ARN. Use it as the WAF logging destination, a CloudWatch Logs subscription target or in producer IAM policies. Changes when the stream is replaced."
  value       = aws_kinesis_firehose_delivery_stream.this.arn
}

output "name" {
  description = "Stream name: <application>-<environment>-<name>, prefixed with aws-waf-logs- when waf_logs_prefix is true."
  value       = aws_kinesis_firehose_delivery_stream.this.name
}

output "role_arn" {
  description = "ARN of the delivery role Firehose assumes. Add it to resource policies the destination needs (OpenSearch domain access policy, collection data access policy, cross-account bucket policy)."
  value       = module.role.arn
}

output "kms_key_arn" {
  description = "ARN of the caller's KMS key, read back from the key check. Never null."
  value       = data.aws_kms_key.this.arn
}

output "log_group_name" {
  description = "Name of the error log group /aws/kinesisfirehose/<stream name>."
  value       = module.log_group.name
}

output "log_group_arn" {
  description = "ARN of the error log group (without the :* suffix)."
  value       = module.log_group.arn
}

output "producer_policy_json" {
  description = "IAM policy JSON for Direct PUT producer roles: firehose:PutRecord and PutRecordBatch on the stream, and kms:Decrypt and GenerateDataKey on the stream key through Firehose. The caller attaches it. null when the source is a Kinesis data stream."
  value       = local.producer_policy_json
}

output "alarm_arns" {
  description = "Map of alarm key to alarm ARN. Empty when alarms.create is false."
  value       = module.alarms.alarm_arns
}
