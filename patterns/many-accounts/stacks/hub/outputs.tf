output "hub_ids" {
  description = "home and second to the hub of this Region."
  type        = object({ home = string, second = string })
  value       = { home = module.hub.id, second = module.hub_second.id }
}

output "pool_ids" {
  description = "Name of each address pool to its ID: home-shared, home-dev, home-prod and second-prod."
  type        = map(string)
  value       = module.addresses.pool_ids
}

output "alarm_topic_arn" {
  description = "SNS topic for alarms of the network account."
  type        = string
  value       = module.alarm_topic.arn
}

output "key_arn" {
  description = "Key of this topic and of the logs of the network account."
  type        = string
  value       = module.key.arn
}
