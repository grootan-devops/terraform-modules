output "key_arn" {
  description = "KMS key of this layer, for a role that reads what it encrypts."
  type        = string
  value       = module.key.arn
}

output "alarm_topic_arn" {
  description = "SNS topic for the alarms and alerts of every layer."
  type        = string
  value       = module.alarm_topic.arn
}
