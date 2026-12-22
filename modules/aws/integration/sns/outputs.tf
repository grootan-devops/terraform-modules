output "id" {
  description = "Topic ARN (the provider id of an SNS topic is its ARN)."
  value       = aws_sns_topic.this.id
}

output "arn" {
  description = "Topic ARN. Pass it to integration/sqs producers, alarms.sns_topic_arn of other modules and the caller's key policy encryption-context condition."
  value       = aws_sns_topic.this.arn
}

output "name" {
  description = "Topic name: <application>-<environment>-<name>, with .fifo on a FIFO topic."
  value       = aws_sns_topic.this.name
}

output "kms_key_arn" {
  description = "ARN of the caller's KMS key that encrypts the topic, read back from the key check."
  value       = data.aws_kms_key.this.arn
}

output "alarm_arns" {
  description = "Map of alarm key to alarm ARN. Empty when alarms are off."
  value       = module.alarms.alarm_arns
}

output "subscription_arns" {
  description = "Map of subscription key to subscription ARN. Empty when there are no subscriptions."
  value       = { for key, subscription in aws_sns_topic_subscription.this : key => subscription.arn }
}
