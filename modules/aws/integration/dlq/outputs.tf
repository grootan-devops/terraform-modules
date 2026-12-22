output "id" {
  description = "Queue ID. The provider sets it to the queue URL."
  value       = aws_sqs_queue.this.id
}

output "arn" {
  description = "DLQ ARN. Pass it to integration/sqs dead_letter_queue_arn, and to SNS subscription or EventBridge target dead-letter settings."
  value       = aws_sqs_queue.this.arn
}

output "name" {
  description = "DLQ name, <application>-<environment>-<name>-dlq, with .fifo for a FIFO DLQ."
  value       = aws_sqs_queue.this.name
}

output "url" {
  description = "DLQ URL, the queue endpoint."
  value       = aws_sqs_queue.this.url
}

output "kms_key_arn" {
  description = "ARN of the caller's KMS key that encrypts the DLQ, read back from the key. Never null."
  value       = data.aws_kms_key.this.arn
}

output "alarm_arns" {
  description = "Map of alarm key to alarm ARN. Empty when alarms are off."
  value       = module.alarms.alarm_arns
}
