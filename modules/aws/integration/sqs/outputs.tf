output "id" {
  description = "ID of the queue, which is its URL."
  type        = string
  value       = aws_sqs_queue.this.id
}

output "arn" {
  description = "ARN of the queue, for targets and dead-letter queues of eventbridge/rules, event_sources of compute/lambda, IAM policies and redrive_sources of another queue. It does not wait for the queue policy; S3 needs ready_arn."
  type        = string
  value       = aws_sqs_queue.this.arn
}

output "ready_arn" {
  description = "The same ARN, but only when the queue policy and the list of redrive_sources are set. For notifications of storage/s3/standard, SNS subscriptions, and dead_letter_queue.existing of another queue. For eventbridge/rules use arn, or Terraform finds a circle."
  type        = string
  value       = aws_sqs_queue.this.arn

  depends_on = [aws_sqs_queue_policy.this, aws_sqs_queue_redrive_allow_policy.this]
}

output "url" {
  description = "URL of the queue, for the settings of an app that sends or receives."
  type        = string
  value       = aws_sqs_queue.this.url
}

output "dead_letter_arn" {
  description = "ARN of the dead-letter queue that this module created, for the policy of a role that reads failed messages. null without one."
  type        = string
  value       = one(aws_sqs_queue.dlq[*].arn)
}

output "dead_letter_url" {
  description = "URL of the dead-letter queue that this module created, for the tool that reads failed messages. null without one."
  type        = string
  value       = one(aws_sqs_queue.dlq[*].url)
}

output "consumer_policy_json" {
  description = "IAM policy that receives and deletes messages of this queue, with kms:Decrypt on your key. For inline_policies of security/iam/role."
  type        = string
  value       = local.access_policy_json["consumer"]
}

output "producer_policy_json" {
  description = "IAM policy that sends messages to this queue, with the rights on your key. For inline_policies of security/iam/role."
  type        = string
  value       = local.access_policy_json["producer"]
}

output "alarm_arns" {
  description = "Alarm key to ARN, for a composite alarm. Empty without alarms."
  type        = map(string)
  value       = module.alarms.alarm_arns
}
