output "id" {
  description = "ID of the registry, which is the ID of the account. Another account uses it in replication.accounts."
  type        = string
  value       = aws_ecr_registry_scanning_configuration.this.registry_id
}

output "alert_rule_arns" {
  description = "Label of each alert to the ARN of its EventBridge rule. Use it in the policy of the SNS topic."
  type        = map(string)
  value       = { for key, rule in aws_cloudwatch_event_rule.alert : key => rule.arn }
}
