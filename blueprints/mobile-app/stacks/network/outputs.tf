output "vpc_id" {
  description = "Network that may connect to the database."
  type        = string
  value       = module.vpc.id
}

output "subnet_ids" {
  description = "Subnets without a way to the internet, one for each zone."
  type        = list(string)
  value       = module.vpc.subnet_ids["app"]
}

output "functions_security_group_id" {
  description = "Security group of the functions."
  type        = string
  value       = module.functions_group.id
}

output "database_security_group_id" {
  description = "Security group of the private door to the database."
  type        = string
  value       = module.database_group.id
}

output "alarm_topic_arn" {
  description = "SNS topic for alarms and alerts."
  type        = string
  value       = module.alarm_topic.arn
}
