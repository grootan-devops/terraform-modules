output "vpc" {
  description = "The network, for a peering: ID, range and route tables."
  type        = object({ id = string, cidr_blocks = list(string), route_table_ids = map(string) })
  value       = { id = module.vpc.id, cidr_blocks = module.vpc.cidr_blocks, route_table_ids = module.vpc.route_table_ids }
}

output "subnet_ids" {
  description = "Tier to its subnets: public, app, database and hub."
  type        = map(list(string))
  value       = module.vpc.subnet_ids
}

output "security_group_ids" {
  description = "Kind of thing to its security group."
  type        = map(string)
  value = {
    load_balancer = module.load_balancer_group.id
    partner       = module.partner_group.id
    app           = module.app_group.id
    database      = module.database_group.id
  }
}

output "alarm_topic_arn" {
  description = "SNS topic for alarms and alerts."
  type        = string
  value       = module.alarm_topic.arn
}

output "zone" {
  description = "Public zone of this account, with the name servers for the network account. Null in the second Region."
  type        = object({ id = string, name = string, name_servers = list(string) })
  value       = one([for zone in module.public_zone : { id = zone.id, name = var.domain_name, name_servers = zone.name_servers }])
}
