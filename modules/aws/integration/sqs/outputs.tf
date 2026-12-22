output "id" {
  description = "Queue ID. The provider sets it to the queue URL."
  value       = aws_sqs_queue.this.id
}

output "arn" {
  description = "Queue ARN. Pass it to the dead-letter queue's source_queue_arns and to consumers' event source mappings."
  value       = aws_sqs_queue.this.arn
}

output "name" {
  description = "Queue name, including the .fifo suffix on a FIFO queue."
  value       = aws_sqs_queue.this.name
}

output "url" {
  description = "Queue URL, the endpoint producers and consumers call."
  value       = aws_sqs_queue.this.url
}

output "kms_key_arn" {
  description = "ARN of the customer managed KMS key that encrypts the queue, read back from the key. Never null."
  value       = data.aws_kms_key.this.arn
}

output "consumer_policy_json" {
  description = "IAM policy JSON for a consumer role: sqs:ReceiveMessage, sqs:DeleteMessage, sqs:GetQueueAttributes and sqs:ChangeMessageVisibility on this queue, and kms:Decrypt on the queue key. Attach it to each consumer role; the module attaches nothing."
  value       = local.consumer_policy
}

output "alarm_arns" {
  description = "Map of alarm key to alarm ARN. Empty when alarms are off."
  value       = module.alarms.alarm_arns
}
