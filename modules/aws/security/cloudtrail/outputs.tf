output "id" {
  description = "Name of the trail."
  type        = string
  value       = aws_cloudtrail.this.name
}

output "arn" {
  description = "ARN of the trail, for the policy of the bucket and the key."
  type        = string
  value       = aws_cloudtrail.this.arn
}

output "home_region" {
  description = "Region in which the trail can be changed."
  type        = string
  value       = aws_cloudtrail.this.home_region
}

output "log_group_name" {
  description = "Name of the log group, for metrics and searches. Null without logs."
  type        = string
  value       = one(module.logs[*].name)
}

output "role_arn" {
  description = "ARN of the role that writes to CloudWatch Logs. Null without logs."
  type        = string
  value       = var.logs.create ? (var.role != null ? var.role.arn : module.role[0].arn) : null
  depends_on  = [module.role]
}

output "alert_rule_arns" {
  description = "Label of each alert to the ARN of its EventBridge rule. Use it in the policy of the SNS topic."
  type        = map(string)
  value       = { for key, rule in aws_cloudwatch_event_rule.alert : key => rule.arn }
}
