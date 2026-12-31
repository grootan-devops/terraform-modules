output "arn" {
  description = "ARN of Security Hub in this account and Region. Null when enabled is false."
  type        = string
  value       = one([for hub in aws_cloudcontrolapi_resource.hub : jsondecode(hub.properties).HubV2Arn])
}

output "alert_rule_arns" {
  description = "Label of each alert to the ARN of its EventBridge rule. Use it in the policy of the SNS topic."
  type        = map(string)
  value       = { for key, rule in aws_cloudwatch_event_rule.alert : key => rule.arn }
}

output "log_group_name" {
  description = "Log group of the module. Null while finding_logs.create is false."
  type        = string
  value       = one(module.log_group[*].name)
}
