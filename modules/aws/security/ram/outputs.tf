output "share_arns" {
  description = "ARN of each shares entry, by key. An account outside the organization passes one to accept_shares."
  type        = map(string)
  value       = { for key, share in aws_ram_resource_share.this : key => share.arn }
  depends_on  = [aws_ram_resource_share_associations_exclusive.this]
}

output "alert_rule_arns" {
  description = "Label of each alert to the ARN of its EventBridge rule. Use it in the policy of the SNS topic."
  type        = map(string)
  value       = { for key, rule in aws_cloudwatch_event_rule.alert : key => rule.arn }
}
