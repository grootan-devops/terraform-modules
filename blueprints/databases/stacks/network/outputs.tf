output "vpc_id" {
  description = "ID of the network."
  type        = string
  value       = module.vpc.id
}

output "app_subnet_ids" {
  description = "Subnets for the apps."
  type        = list(string)
  value       = module.vpc.subnet_ids["app"]
}

output "apps_security_group_id" {
  description = "Security group for each app that uses a database. Whoever has it reaches all of them, and then still needs a login."
  type        = string
  value       = module.apps_group.id
}

output "database_subnet_ids" {
  description = "Subnets for the databases."
  type        = list(string)
  value       = module.vpc.subnet_ids["database"]
}

output "database_subnet_ids_by_zone" {
  description = "The same by zone, for the search."
  type        = map(string)
  value       = module.vpc.subnet_ids_by_zone["database"]
}

output "database_security_group_ids" {
  description = "Word in uses to its security group."
  type        = map(string)
  value       = merge({ for word, group in module.database_group : word => group.id }, { for group in module.proxy_group : "postgres-proxy" => group.id })
}

output "alarm_topic_arn" {
  description = "SNS topic for alarms and alerts."
  type        = string
  value       = module.alarm_topic.arn
}
