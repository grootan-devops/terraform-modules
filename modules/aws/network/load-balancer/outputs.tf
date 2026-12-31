output "id" {
  description = "ARN of the load balancer. AWS has no other ID. Null with create_load_balancer = false."
  type        = string
  value       = one(aws_lb.this[*].id)
}

output "arn" {
  description = "ARN of the load balancer, for association_arns of network/waf, zonal_autoshift of network/arc, network/global-accelerator and network/vpc-endpoint-service."
  type        = string
  value       = one(aws_lb.this[*].arn)
}

output "dns_name" {
  description = "Address of the load balancer, for alias.name of a record in network/route53/zone."
  type        = string
  value       = one(aws_lb.this[*].dns_name)
}

output "zone_id" {
  description = "Zone of dns_name, for alias.zone_id of a record in network/route53/zone."
  type        = string
  value       = one(aws_lb.this[*].zone_id)
}

output "arn_suffix" {
  description = "Last part of the ARN, for the LoadBalancer dimension of dashboards and for scaling by requests."
  type        = string
  value       = one(aws_lb.this[*].arn_suffix)
}

output "target_group_arns" {
  description = "Key of target_groups to its ARN, for compute/ecs and target_group_arns of compute/ec2. Ready only when the listeners exist, because ECS refuses a group without a load balancer."
  type        = map(string)
  value       = { for key, group in aws_lb_target_group.this : key => group.arn }
  depends_on  = [aws_lb_listener.this, aws_lb_listener.ecs_release, aws_lb_listener_rule.this, aws_lb_listener_rule.ecs_release]
}

output "target_group_arn_suffixes" {
  description = "Key of target_groups to the last part of its ARN, for the TargetGroup dimension and for scaling by requests."
  type        = map(string)
  value       = { for key, group in aws_lb_target_group.this : key => group.arn_suffix }
}

output "listener_arns" {
  description = "Key of listeners to its ARN, for rules of other stacks, VPC links of integration/api-gateway/http, and with type network for listener_rule_arn of compute/ecs."
  type        = map(string)
  value       = local.listener_arns
}

output "listener_rule_arns" {
  description = "\"<listener>/<rule>\" to the ARN of the rule, for listener_rule_arn and test_listener_rule_arn of compute/ecs."
  type        = map(string)
  value       = { for key, rule in merge(aws_lb_listener_rule.this, aws_lb_listener_rule.ecs_release) : key => rule.arn }
}

output "trust_store_arns" {
  description = "Key of trust_stores to its ARN, for client_certificates.trust_store_arn of another call."
  type        = map(string)
  value       = { for key, store in aws_lb_trust_store.this : key => store.arn }
}

output "alarm_arns" {
  description = "Alarm key to alarm ARN, for a composite alarm. Empty when alarms are off."
  type        = map(string)
  value       = module.alarms.alarm_arns
}

output "global_accelerator_attachment_arn" {
  description = "For attachment_arn of network/global-accelerator in the accounts of global_accelerator_account_ids. Null without them."
  type        = string
  value       = one(aws_globalaccelerator_cross_account_attachment.this[*].arn)
}
