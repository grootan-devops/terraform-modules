output "dashboard_arns" {
  description = "ARN of each dashboard, by key."
  type        = map(string)
  value       = { for key, dashboard in aws_cloudwatch_dashboard.this : key => dashboard.dashboard_arn }
}

output "dashboard_names" {
  description = "Name of each dashboard, by key, as the console shows it."
  type        = map(string)
  value       = { for key, dashboard in aws_cloudwatch_dashboard.this : key => dashboard.dashboard_name }
}

output "insight_rule_arns" {
  description = "ARN of each rule: by key for insight_rules, and by <key>/<template> for managed_insight_rules."
  type        = map(string)
  value = merge(
    { for key, rule in aws_cloudwatch_contributor_insight_rule.this : key => rule.resource_arn },
    { for key, rule in aws_cloudwatch_contributor_managed_insight_rule.this : key => rule.arn },
  )
}

output "insight_rule_names" {
  description = "Name of each rule, with the same keys as insight_rule_arns. Use it in INSIGHT_RULE_METRIC for alarms and dashboards."
  type        = map(string)
  value = merge(
    { for key, rule in aws_cloudwatch_contributor_insight_rule.this : key => rule.rule_name },
    { for key, rule in aws_cloudwatch_contributor_managed_insight_rule.this : key => rule.rule_name },
  )
}
