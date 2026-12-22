output "id" {
  description = "Stream ID. Equals the stream ARN."
  value       = aws_kinesis_stream.this.id
}

output "arn" {
  description = "Stream ARN. Use it as a Lambda event source or a Firehose source stream."
  value       = aws_kinesis_stream.this.arn
}

output "stream_arn" {
  description = "Stream ARN, the same value as arn, for callers that wire a stream_arn contract."
  value       = aws_kinesis_stream.this.arn
}

output "name" {
  description = "Stream name, <application>-<environment>-<name>."
  value       = aws_kinesis_stream.this.name
}

output "kms_key_arn" {
  description = "ARN of the caller's KMS key that encrypts the stream, read back from the key check (an ARN even when a key ID was given)."
  value       = data.aws_kms_key.this.arn
}

output "consumer_arns" {
  description = "Map of consumers key to enhanced fan-out consumer ARN. The consumer itself is named <application>-<environment>-<name>-<key>. Empty when consumers is empty."
  value       = { for name, consumer in aws_kinesis_stream_consumer.this : name => consumer.arn }
}

output "producer_policy_json" {
  description = "Identity policy JSON for producer roles: put records on this stream and kms:GenerateDataKey on the key, scoped by the kms:EncryptionContext:aws:kinesis:arn condition. Attach it to each producer role; the module attaches nothing."
  value       = local.producer_policy_json
}

output "consumer_policy_json" {
  description = "Identity policy JSON for shared-throughput reader roles: read records from this stream and kms:Decrypt on the key, scoped by the kms:EncryptionContext:aws:kinesis:arn condition. Attach it to each reader role; the module attaches nothing."
  value       = local.consumer_policy_json
}

output "consumer_efo_policy_json" {
  description = "Map of consumers key to identity policy JSON for that enhanced fan-out consumer's roles: describe the stream, subscribe to shards through the consumer, and kms:Decrypt on the key with the stream encryption context. Empty when consumers is empty."
  value       = local.consumer_efo_policy_json
}

output "alarm_arns" {
  description = "Map of alarm key to alarm ARN. Empty when alarms.create is false."
  value       = module.alarms.alarm_arns
}
