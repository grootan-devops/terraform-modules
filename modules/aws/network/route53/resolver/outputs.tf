output "id" {
  description = "ID of the outbound endpoint, else the inbound endpoint. Null when the module creates no endpoint (shared rules only)."
  value       = try(aws_route53_resolver_endpoint.this["outbound"].id, aws_route53_resolver_endpoint.this["inbound"].id, null)
}

output "arn" {
  description = "ARN of the outbound endpoint, else the inbound endpoint. Null when the module creates no endpoint (shared rules only)."
  value       = try(aws_route53_resolver_endpoint.this["outbound"].arn, aws_route53_resolver_endpoint.this["inbound"].arn, null)
}

output "name" {
  description = "Rendered name <application>-<environment>-<name>, the base of every Resolver name."
  value       = local.rendered_name
}

output "kms_key_arn" {
  description = "ARN of the caller's KMS key, read back by the inline key check. Never null."
  value       = data.aws_kms_key.this.arn
}

output "endpoint_ids" {
  description = "Endpoint IDs keyed inbound and outbound. Only created endpoints are present."
  value       = { for direction, endpoint in aws_route53_resolver_endpoint.this : direction => endpoint.id }
}

output "endpoint_arns" {
  description = "Endpoint ARNs keyed inbound and outbound. Only created endpoints are present."
  value       = { for direction, endpoint in aws_route53_resolver_endpoint.this : direction => endpoint.arn }
}

output "endpoint_ip_addresses" {
  description = "IPv4 addresses of each endpoint, keyed inbound and outbound (known after apply when AWS assigns them). Point on-premises forwarders at the inbound addresses. Replacing an endpoint changes auto-assigned addresses."
  value       = { for direction, endpoint in aws_route53_resolver_endpoint.this : direction => compact([for address in endpoint.ip_address : address.ip]) }
}

output "endpoint_ipv6_addresses" {
  description = "IPv6 addresses of each endpoint, keyed inbound and outbound; an empty list for an IPV4 endpoint."
  value       = { for direction, endpoint in aws_route53_resolver_endpoint.this : direction => compact([for address in endpoint.ip_address : address.ipv6]) }
}

output "security_group_ids" {
  description = "ID of the module-owned security group of each endpoint, keyed inbound and outbound."
  value       = { for direction, group in aws_security_group.this : direction => group.id }
}

output "rule_ids" {
  description = "Resolver rule IDs keyed by rules key. Empty when rules is empty."
  value       = { for key, rule in aws_route53_resolver_rule.this : key => rule.id }
}

output "rule_arns" {
  description = "Resolver rule ARNs keyed by rules key, for sharing with security/ram. Empty when rules is empty."
  value       = { for key, rule in aws_route53_resolver_rule.this : key => rule.arn }
}

output "rule_association_ids" {
  description = "Rule association IDs keyed <rule key>/<vpc key>, for rules and shared_rules."
  value       = { for key, association in aws_route53_resolver_rule_association.this : key => association.id }
}

output "query_log_config_id" {
  description = "ID of the query log config the VPCs are associated with: the module's, or logging.existing_config_id. Null when logging.create = false."
  value       = try(aws_route53_resolver_query_log_config.this[0].id, data.aws_route53_resolver_query_log_config.existing[0].id, null)
}

output "query_log_config_arn" {
  description = "ARN of the query log config the VPCs are associated with: the module's, or the existing one. Null when logging.create = false."
  value       = try(aws_route53_resolver_query_log_config.this[0].arn, data.aws_route53_resolver_query_log_config.existing[0].arn, null)
}

output "log_group_name" {
  description = "Query log group name /aws/route53resolver/<application>-<environment>-<name>/query-logs. Null unless the module created the log group."
  value       = try(module.query_log_group[0].name, null)
}

output "log_group_arn" {
  description = "Query log group ARN without :*. Null unless the module created the log group."
  value       = try(module.query_log_group[0].arn, null)
}

output "alarm_arns" {
  description = "Map of alarm key to alarm ARN. Empty when alarms.create = false."
  value       = try(module.alarms[0].alarm_arns, {})
}
