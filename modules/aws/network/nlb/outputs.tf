output "id" {
  description = "ID of the load balancer (its ARN)."
  value       = aws_lb.this.id
}

output "arn" {
  description = "ARN of the load balancer. Use it for a PrivateLink endpoint service."
  value       = aws_lb.this.arn
}

output "name" {
  description = "Final load balancer name, truncated with a hash when the rendered name is longer than 32 characters."
  value       = aws_lb.this.name
}

output "dns_name" {
  description = "DNS name of the load balancer, for Route 53 alias records."
  value       = aws_lb.this.dns_name
}

output "endpoint" {
  description = "Endpoint of the load balancer. Equal to dns_name."
  value       = aws_lb.this.dns_name
}

output "zone_id" {
  description = "Route 53 hosted zone ID of the load balancer, for alias records."
  value       = aws_lb.this.zone_id
}

output "arn_suffix" {
  description = "ARN suffix (net/<name>/<id>), the CloudWatch LoadBalancer dimension."
  value       = aws_lb.this.arn_suffix
}

output "security_group_id" {
  description = "ID of the module-created security group. Null when security_group.enabled = false or create = false."
  value       = one(aws_security_group.this[*].id)
}

output "security_group_ids" {
  description = "IDs of all security groups attached to the load balancer (module-created and additional). Empty when security_group.enabled = false."
  value       = local.security_group_ids
}

output "target_group_arns" {
  description = "Map of target group key to target group ARN. Empty when no target groups are defined."
  value       = { for k, tg in aws_lb_target_group.this : k => tg.arn }
}

output "target_group_arn_suffixes" {
  description = "Map of target group key to ARN suffix (targetgroup/<name>/<id>), the CloudWatch TargetGroup dimension."
  value       = { for k, tg in aws_lb_target_group.this : k => tg.arn_suffix }
}

output "listener_arns" {
  description = "Map of listener key to listener ARN. Empty when no listeners are defined."
  value       = { for k, l in aws_lb_listener.this : k => l.arn }
}

output "listener_rule_arns" {
  description = "Map of <listener>/<rule> key to listener rule ARN. Empty when no rules are defined."
  value       = { for k, r in aws_lb_listener_rule.this : k => r.arn }
}

output "access_logs_bucket_policy_statement_json" {
  description = "Bucket policy document (JSON) with the two statements log delivery needs on the caller's access log bucket. Add it with source_policy_documents. Null when access logs are off."
  value       = local.access_logs_bucket_policy
}

output "access_logs_key_policy_statement_json" {
  description = "Key policy document (JSON) with the statement log delivery needs when the log bucket uses SSE-KMS with a customer managed key. Null when access logs are off."
  value       = local.access_logs_key_policy
}

output "alarm_arns" {
  description = "Map of alarm key to alarm ARN. Empty when alarms are off."
  value       = module.alarms.alarm_arns
}
