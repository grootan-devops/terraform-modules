output "rule_group_ids" {
  description = "ID of each rule group, by key of rule_groups. For associations[*].rule_group_id of another call and for resolved IP validation of Network Firewall."
  type        = map(string)
  value       = { for key, group in aws_route53_resolver_firewall_rule_group.this : key => group.id }
  depends_on  = [aws_route53_resolver_firewall_rule.this]
}

output "rule_group_arns" {
  description = "ARN of each rule group, by key of rule_groups. Share it with security/ram."
  type        = map(string)
  value       = { for key, group in aws_route53_resolver_firewall_rule_group.this : key => group.arn }
  depends_on  = [aws_route53_resolver_firewall_rule.this]
}

output "alarm_arns" {
  description = "Alarm key to alarm ARN, for a composite alarm. Empty when alarms are off."
  type        = map(string)
  value       = module.alarms.alarm_arns
}

output "alert_rule_arns" {
  description = "Label of each alert to the ARN of its EventBridge rule. Use it in the policy of the SNS topic."
  type        = map(string)
  value       = { for key, rule in aws_cloudwatch_event_rule.alert : key => rule.arn }
}
