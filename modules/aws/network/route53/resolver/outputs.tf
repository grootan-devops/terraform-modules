output "endpoint_ids" {
  description = "Key of endpoints to its ID, for rules[*].endpoint_id of another call."
  type        = map(string)
  value       = { for key, endpoint in aws_route53_resolver_endpoint.this : key => endpoint.id }
}

output "endpoint_ip_addresses" {
  description = "Key of endpoints to its addresses, sorted. Enter those of an inbound endpoint as the DNS servers in your data centre, and use them in dhcp options and security groups."
  type        = map(list(string))
  value = {
    for key, endpoint in aws_route53_resolver_endpoint.this : key => sort(flatten([for address in endpoint.ip_address : compact([address.ip, address.ipv6])]))
  }
}

output "rule_ids" {
  description = "Key of rules to its ID, for shared_rules[*].rule_id of another account."
  type        = map(string)
  value       = { for key, rule in aws_route53_resolver_rule.this : key => rule.id }
}

output "rule_arns" {
  description = "Key of rules to its ARN. Share it with resource_arns of security/ram."
  type        = map(string)
  value       = { for key, rule in aws_route53_resolver_rule.this : key => rule.arn }
}

output "query_log_config_id" {
  description = "ID of the query log configuration, for shared_query_logs[*].config_id of another account. Null when query logs are off."
  type        = string
  value       = one(aws_route53_resolver_query_log_config.this[*].id)
}

output "query_log_config_arn" {
  description = "ARN of the query log configuration. Share it with resource_arns of security/ram. Null when query logs are off."
  type        = string
  value       = one(aws_route53_resolver_query_log_config.this[*].arn)
}

output "query_log_group_name" {
  description = "Name of the log group, for metric filters and observability/cloudwatch/dashboard. Null when the module makes none."
  type        = string
  value       = one(module.query_log_group[*].name)
}

output "alarm_arns" {
  description = "Alarm key to alarm ARN, for a composite alarm. Empty when alarms are off."
  type        = map(string)
  value       = module.alarms.alarm_arns
}
