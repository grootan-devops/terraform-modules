output "id" {
  description = "ID of the stream, which is its ARN."
  type        = string
  value       = aws_kinesis_stream.this.id
}

output "arn" {
  description = "ARN of the stream, for event_sources of compute/lambda, integration/eventbridge/pipe, the source of analytics/firehose, access.stream_arns of analytics/glue and kinesis_stream of database/dynamodb. It is ready before the policy, so that the policy can name roles that use this ARN."
  type        = string
  value       = aws_kinesis_stream.this.arn
}

output "name" {
  description = "Name of the stream, for writers that take a name and not an ARN."
  type        = string
  value       = aws_kinesis_stream.this.name
}

output "consumer_arns" {
  description = "Label of each consumer to its ARN. A reader takes it in place of the ARN of the stream. Empty without consumers."
  type        = map(string)
  value       = { for label, consumer in aws_kinesis_stream_consumer.this : label => consumer.arn }
}

output "producer_policy_json" {
  description = "IAM policy for a role that writes records, with the key. Attach it with inline_policies of security/iam/role."
  type        = string
  value       = local.producer_policy_json
}

output "reader_policy_json" {
  description = "IAM policy for a role that reads records and shares the speed with other readers, with the key. Attach it with inline_policies of security/iam/role."
  type        = string
  value       = local.reader_policy_json
}

output "consumer_policy_jsons" {
  description = "Label of each consumer to the IAM policy of the role that reads with it, with the key. Attach it with inline_policies of security/iam/role."
  type        = map(string)
  value       = local.consumer_policy_jsons
}

output "alarm_arns" {
  description = "Alarm key to alarm ARN, for a composite alarm. Empty when alarms are off."
  type        = map(string)
  value       = module.alarms.alarm_arns
}
