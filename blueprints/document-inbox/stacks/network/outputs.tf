output "subnet_ids" {
  description = "Subnets of the functions, the checker and the file system, without a way to the internet."
  type        = list(string)
  value       = module.vpc.subnet_ids["work"]
}

output "subnet_ids_by_zone" {
  description = "The same subnets by zone."
  type        = map(string)
  value       = module.vpc.subnet_ids_by_zone["work"]
}

output "functions_security_group_id" {
  description = "Security group of the functions."
  type        = string
  value       = module.functions_group.id
}

output "files_security_group_id" {
  description = "Security group of the file system."
  type        = string
  value       = module.files_group.id
}

output "checker_security_group_id" {
  description = "Security group of the checker, without any rule."
  type        = string
  value       = module.checker_group.id
}

output "alarm_topic_arn" {
  description = "SNS topic for alarms and alerts."
  type        = string
  value       = module.alarm_topic.arn
}
