output "jobs_queue" {
  description = "Queue with the work, and the rights to take work from it and to add more."
  type        = object({ arn = string, url = string, producer_policy_json = string })
  value       = { arn = module.jobs.arn, url = module.jobs.url, producer_policy_json = module.jobs.producer_policy_json }
}

output "incoming_bucket" {
  description = "Bucket whose new files become jobs."
  type        = object({ name = string, reader_policy_json = string, writer_policy_json = string })
  value       = { name = module.incoming.name, reader_policy_json = module.incoming.reader_policy_json, writer_policy_json = module.incoming.writer_policy_json }
}

output "results_bucket" {
  description = "Bucket for what the worker makes."
  type        = object({ name = string, reader_policy_json = string, writer_policy_json = string })
  value       = { name = module.results.name, reader_policy_json = module.results.reader_policy_json, writer_policy_json = module.results.writer_policy_json }
}

output "key_arn" {
  description = "KMS key of the queue and the files."
  type        = string
  value       = module.key.arn
}

output "alarm_topic_arn" {
  description = "SNS topic for alarms and alerts."
  type        = string
  value       = module.alarm_topic.arn
}
