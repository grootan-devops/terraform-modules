output "vpc_id" {
  description = "ID of the network."
  type        = string
  value       = module.vpc.id
}

output "public_subnet_ids" {
  description = "Subnets for the load balancer."
  type        = list(string)
  value       = module.vpc.subnet_ids["public"]
}

output "app_subnet_ids" {
  description = "Subnets for the containers."
  type        = list(string)
  value       = module.vpc.subnet_ids["app"]
}

output "database_subnet_ids" {
  description = "Subnets for the database, without a way to the internet."
  type        = list(string)
  value       = module.vpc.subnet_ids["database"]
}

output "load_balancer_security_group_id" {
  description = "Security group of the load balancer."
  type        = string
  value       = module.load_balancer_group.id
}

output "app_security_group_id" {
  description = "Security group of the containers."
  type        = string
  value       = module.app_group.id
}

output "database_security_group_id" {
  description = "Security group of the database."
  type        = string
  value       = module.database_group.id
}

output "alarm_topic_arn" {
  description = "SNS topic for alarms and alerts."
  type        = string
  value       = module.alarm_topic.arn
}
