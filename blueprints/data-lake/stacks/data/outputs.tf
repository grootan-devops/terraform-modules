output "files" {
  description = "Bucket with landing/ for new files, code/ for scripts and quarantine/ for bad rows."
  type        = object({ name = string, arn = string })
  value       = module.files.ready
}

output "lake" {
  description = "Table bucket with the layers bronze, silver and gold."
  type        = object({ name = string, arn = string })
  value       = { name = module.lake.name, arn = module.lake.arn }
}

output "loader_policy_json" {
  description = "Lets an app or a scraper put files into the bucket."
  type        = string
  value       = module.files.writer_policy_json
}

output "key_arn" {
  description = "KMS key of the files and tables."
  type        = string
  value       = module.key.arn
}

output "alarm_topic_arn" {
  description = "SNS topic for alarms and alerts."
  type        = string
  value       = module.alarm_topic.arn
}
