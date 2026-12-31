output "vpc_id" {
  description = "ID of the network."
  type        = string
  value       = module.vpc.id
}

output "subnet_ids" {
  description = "Tier to its subnets: public, app and database."
  type        = map(list(string))
  value       = module.vpc.subnet_ids
}

output "app_subnet_ids_by_zone" {
  description = "Zone to its subnet for apps."
  type        = map(string)
  value       = module.vpc.subnet_ids_by_zone["app"]
}

output "route_table_ids" {
  description = "Label to route table, for the ways to the warehouse."
  type        = map(string)
  value       = module.vpc.route_table_ids
}

output "security_group_ids" {
  description = "Who opens a door for whom: one security group for each kind of thing."
  type        = map(string)
  value = {
    load_balancer  = module.load_balancer_group.id
    app            = module.app_group.id
    functions      = module.functions_group.id
    servers        = module.servers_group.id
    team           = module.team_group.id
    database_proxy = module.proxy_group.id
    database       = module.database_group.id
    cache          = module.cache_group.id
    files          = module.files_group.id
    reports        = module.reports_group.id
  }
}

output "alarm_topic_arn" {
  description = "SNS topic for alarms and alerts."
  type        = string
  value       = module.alarm_topic.arn
}

output "alarm_key_arn" {
  description = "Key of the alarm topic. Who sends a message there needs it."
  type        = string
  value       = module.key.arn
}
