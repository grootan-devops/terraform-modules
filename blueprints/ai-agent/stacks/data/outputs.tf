output "documents_bucket_name" {
  description = "Bucket for the documents."
  type        = string
  value       = module.documents.name
}

output "knowledge" {
  description = "Knowledge base with the documents."
  type        = object({ id = string, arn = string })
  value       = { id = module.knowledge.id, arn = module.knowledge.arn }
}

output "alarm_topic_arn" {
  description = "SNS topic for alarms and alerts."
  type        = string
  value       = module.alarm_topic.arn
}
