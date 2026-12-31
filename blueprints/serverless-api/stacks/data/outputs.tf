output "table" {
  description = "Name of the table, and the right to read and write it."
  type        = object({ name = string, reader_policy_json = string, writer_policy_json = string })
  value       = { name = module.table.name, reader_policy_json = module.table.reader_policy_json, writer_policy_json = module.table.writer_policy_json }
}

output "login" {
  description = "Who issues the tokens, and the ID of the app that they are for."
  type        = object({ issuer_url = string, client_id = string, user_pool_id = string })
  value       = { issuer_url = module.login.issuer_url, client_id = module.login.client_ids["app"], user_pool_id = module.login.id }
}

output "alarm_topic_arn" {
  description = "SNS topic for alarms and alerts."
  type        = string
  value       = module.alarm_topic.arn
}
