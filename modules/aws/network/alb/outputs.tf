output "id" {
  description = "Load balancer ID (the same value as arn)."
  value       = aws_lb.this.id
}

output "arn" {
  description = "Load balancer ARN. Use it for WAF associations, Shield and Global Accelerator endpoints."
  value       = aws_lb.this.arn
}

output "name" {
  description = "Load balancer name: <application>-<environment>-<name>, truncated to 27 characters plus - and a 4-character hash when longer than 32."
  value       = aws_lb.this.name
}

output "dns_name" {
  description = "DNS name of the load balancer. Use it with zone_id for Route 53 alias records and as a CloudFront origin."
  value       = aws_lb.this.dns_name
}

output "endpoint" {
  description = "Endpoint of the load balancer; the same value as dns_name."
  value       = aws_lb.this.dns_name
}

output "zone_id" {
  description = "Canonical hosted zone ID of the load balancer, for Route 53 alias records."
  value       = aws_lb.this.zone_id
}

output "arn_suffix" {
  description = "ARN suffix (app/<name>/<id>) used as the LoadBalancer dimension of CloudWatch metrics."
  value       = aws_lb.this.arn_suffix
}

output "security_group_id" {
  description = "ID of the security group the module created, or null when security_group.create = false. Targets add an ingress rule that references it."
  value       = try(aws_security_group.this[0].id, null)
}

output "target_group_arns" {
  description = "Map of target group key to target group ARN, for ECS services and Auto Scaling groups."
  value       = { for key, target_group in aws_lb_target_group.this : key => target_group.arn }
}

output "target_group_arn_suffixes" {
  description = "Map of target group key to ARN suffix (targetgroup/<name>/<id>), the TargetGroup dimension of CloudWatch metrics."
  value       = { for key, target_group in aws_lb_target_group.this : key => target_group.arn_suffix }
}

output "listener_arns" {
  description = "Map of listener key to listener ARN."
  value       = { for key, listener in aws_lb_listener.this : key => listener.arn }
}

output "listener_rule_arns" {
  description = "Map of <listener key>/<rule key> to listener rule ARN."
  value       = { for key, rule in aws_lb_listener_rule.this : key => rule.arn }
}

output "access_logs_bucket_policy_statement_json" {
  description = "Bucket policy document (Version and one statement) that lets Elastic Load Balancing write access logs, and connection and health-check logs that use the same bucket, to the caller's bucket. Pass it to source_policy_documents of the bucket policy. Null when access logs are off."
  value       = local.access_logs_bucket_policy_json
}

output "alarm_arns" {
  description = "Map of alarm key to alarm ARN. Empty when alarms.create = false."
  value       = module.alarms.alarm_arns
}
