output "security_topic_arn" {
  description = "SNS topic for security messages."
  type        = string
  value       = module.security_topic.arn
}

output "history_bucket_name" {
  description = "Bucket with the files of CloudTrail and Config."
  type        = string
  value       = module.history.name
}
