output "id" {
  description = "Accelerator ID: the final part of the accelerator ARN, used as the Accelerator dimension of the AWS/GlobalAccelerator metrics."
  value       = local.accelerator_id
}

output "arn" {
  description = "ARN of the accelerator."
  value       = aws_globalaccelerator_accelerator.this.arn
}

output "name" {
  description = "Name of the accelerator (<application>-<environment>-<name>)."
  value       = aws_globalaccelerator_accelerator.this.name
}

output "endpoint" {
  description = "DNS name of the accelerator (same value as dns_name)."
  value       = aws_globalaccelerator_accelerator.this.dns_name
}

output "dns_name" {
  description = "DNS name of the accelerator. It resolves to the IPv4 static IPs."
  value       = aws_globalaccelerator_accelerator.this.dns_name
}

output "dual_stack_dns_name" {
  description = "Dual-stack DNS name (IPv4 and IPv6 static IPs). Empty unless accelerator.ip_address_type is DUAL_STACK."
  value       = aws_globalaccelerator_accelerator.this.dual_stack_dns_name
}

output "hosted_zone_id" {
  description = "Route 53 hosted zone ID for an alias record that points at the accelerator (Z2BJ6XQ5FK7U4H)."
  value       = aws_globalaccelerator_accelerator.this.hosted_zone_id
}

output "ip_sets" {
  description = "Static IP address sets of the accelerator: a list of objects with ip_family and ip_addresses."
  value = [
    for s in aws_globalaccelerator_accelerator.this.ip_sets : {
      ip_family    = s.ip_family
      ip_addresses = s.ip_addresses
    }
  ]
}

output "listener_arns" {
  description = "Map of listener key to listener ARN."
  value       = { for k, l in aws_globalaccelerator_listener.this : k => l.arn }
}

output "endpoint_group_arns" {
  description = "Map of \"<listener key>/<region>\" to endpoint group ARN."
  value       = { for k, g in aws_globalaccelerator_endpoint_group.this : k => g.arn }
}

output "alarm_arns" {
  description = "Map of alarm key to alarm ARN. Empty when alarms.create is false."
  value       = module.alarms.alarm_arns
}

output "flow_logs_bucket_policy_json" {
  description = "Bucket policy JSON that lets delivery.logs.amazonaws.com write this accelerator's flow logs to flow_logs.s3_bucket. Merge it into the bucket's policy. Null when flow logs are off."
  value       = local.flow_logs_bucket_policy_json
}
