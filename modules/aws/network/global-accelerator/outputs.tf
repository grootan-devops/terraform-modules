output "id" {
  description = "ID of the accelerator, which the provider sets to its ARN."
  type        = string
  value       = aws_globalaccelerator_accelerator.this.id
}

output "arn" {
  description = "ARN of the accelerator."
  type        = string
  value       = aws_globalaccelerator_accelerator.this.arn
}

output "dns_name" {
  description = "DNS name of the accelerator. Point a Route 53 alias record at it, with hosted_zone_id."
  type        = string
  value       = aws_globalaccelerator_accelerator.this.dns_name
}

output "dual_stack_dns_name" {
  description = "DNS name with IPv4 and IPv6 addresses. Empty while ip_address_type is IPV4."
  type        = string
  value       = aws_globalaccelerator_accelerator.this.dual_stack_dns_name
}

output "hosted_zone_id" {
  description = "Hosted zone ID of Global Accelerator, for the alias record."
  type        = string
  value       = aws_globalaccelerator_accelerator.this.hosted_zone_id
}

output "ip_addresses" {
  description = "The fixed IP addresses of the accelerator, for allow lists and A records."
  type        = list(string)
  value       = flatten(aws_globalaccelerator_accelerator.this.ip_sets[*].ip_addresses)
}

output "flow_logs_bucket_policy_statements" {
  description = "Statements that the flow log bucket needs. Pass them to policy_statements of storage/s3/standard. Empty while flow_logs is null."
  type = map(object({
    actions           = list(string)
    resource_suffixes = list(string)
    principals        = list(object({ type = string, identifiers = list(string) }))
    conditions        = list(object({ test = string, variable = string, values = list(string) }))
  }))
  value = { for key, statement in local.flow_logs_statements : key => statement if var.flow_logs != null }
}

output "alarm_arns" {
  description = "ARN of each alarm by key, in us-west-2. Empty while alarms are off."
  type        = map(string)
  value       = { for key, alarm in aws_cloudwatch_metric_alarm.this : key => alarm.arn }
}
