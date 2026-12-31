output "region_switch_plan_arns" {
  description = "Key of region_switch_plans to its ARN, for a step with plan in another plan, security/ram, and the policy of who may start it."
  type        = map(string)
  value       = { for key, plan in aws_arcregionswitch_plan.this : key => plan.arn }
}

output "role_arns" {
  description = "Key of region_switch_plans to the ARN of its role. Allow it in the EKS access entries, the KMS key of the report bucket and the roles of other accounts."
  type        = map(string)
  value       = local.role_arns
}

output "health_check_ids" {
  description = "Key of region_switch_plans to <record name>/<Region> to the ID of the health check that AWS makes for a health_check step. Use it as records[*].health_check_id of network/route53/zone. AWS needs some minutes to make them, so the map can be empty after the first apply."
  type        = map(map(string))
  value = {
    for key, checks in data.aws_arcregionswitch_route53_health_checks.this : key => {
      for check in checks.health_checks : "${trimsuffix(check.record_name, ".")}/${check.region}" => check.health_check_id
    }
  }
}

output "cluster_arn" {
  description = "ARN of the routing control cluster, for routing_control_cluster.arn of other calls. Null without one."
  type        = string
  value       = local.cluster_arn
}

output "cluster_endpoints" {
  description = "Region to the endpoint of the cluster. Keep them in your runbook: you change a control through any of them when a Region is down. Empty when this call makes no cluster."
  type        = map(string)
  value       = { for endpoint in try(aws_route53recoverycontrolconfig_cluster.this[0].cluster_endpoints, []) : endpoint.region => endpoint.endpoint }
}

output "routing_control_arns" {
  description = "Routing control as <panel>/<control> to its ARN, for health_checks[*].routing_control.arn of network/route53/zone."
  type        = map(string)
  value       = local.routing_control_arns
  depends_on  = [aws_route53recoverycontrolconfig_safety_rule.this]
}

output "alert_rule_arns" {
  description = "Label of each alert to the ARN of its EventBridge rule. Use it in the policy of the SNS topic."
  type        = map(string)
  value       = { for key, rule in aws_cloudwatch_event_rule.alert : key => rule.arn }
}
