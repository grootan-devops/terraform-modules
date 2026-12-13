# Baseline outputs per standard section 4. Module-specific outputs (queue_url,
# dlq_arn, dlq_url, consumer_policy_arns) are listed in the README.

output "id" {
  description = "Source queue ID. For SQS the provider sets the ID to the queue URL."
  value       = aws_sqs_queue.this.id
}

output "arn" {
  description = "Source queue ARN. Use it for Lambda event source mappings, EventBridge targets and SNS subscriptions."
  value       = aws_sqs_queue.this.arn
}

output "name" {
  description = "Source queue name ({application}-{environment}-{name})."
  value       = aws_sqs_queue.this.name
}

output "queue_url" {
  description = "Source queue URL, the endpoint producers and consumers call. Same value as id, exported under an explicit name."
  value       = aws_sqs_queue.this.url
}

output "dlq_arn" {
  description = "Dead-letter queue ARN."
  value       = aws_sqs_queue.dlq.arn
}

output "dlq_url" {
  description = "Dead-letter queue URL, used to inspect and redrive failed messages."
  value       = aws_sqs_queue.dlq.url
}

output "kms_key_arn" {
  description = "ARN of the KMS key that encrypts both queues: the created key, or the key ARN read from kms.key_id. Null when kms.create = false (SQS-owned encryption)."
  value       = local.kms_key_arn
}

output "alarm_arns" {
  description = "Map of alarm key to CloudWatch alarm ARN. Empty when alarms are off."
  value       = module.alarms.alarm_arns
}

output "consumer_policy_arns" {
  description = "Map of event_sources key to the ARN of the consumer IAM policy the module created. Roles in another account are not attached automatically: attach the policy there yourself."
  value       = { for key, policy in aws_iam_policy.consumer : key => policy.arn }
}
