output "id" {
  description = "ID of the web ACL."
  type        = string
  value       = aws_wafv2_web_acl.this.id
}

output "arn" {
  description = "ARN of the web ACL, for web_acl_id of a CloudFront distribution, and for resources that take it directly. Ready only when the rules exist."
  type        = string
  value       = aws_wafv2_web_acl.this.arn
  depends_on  = [aws_wafv2_web_acl_rule.managed, aws_wafv2_web_acl_rule.own, aws_wafv2_web_acl_rule.rule_group]
}

output "own_rule_group_arn" {
  description = "ARN of the rule group with your own rules, for rule_groups of another call in the same account and scope. Null without own rules."
  type        = string
  value       = one(aws_wafv2_rule_group.own[*].arn)
}

output "captcha_api_key" {
  description = "Key for the captcha JavaScript on your own page. Browsers see it, and it works only on captcha_key_domains. Null without them."
  type        = string
  value       = one(aws_wafv2_api_key.this[*].api_key)
  sensitive   = true
}

output "log_group_name" {
  description = "Name of the log group, for metric filters and observability/cloudwatch/dashboard. Null when the module makes none."
  type        = string
  value       = one(module.log_group[*].name)
}

output "alarm_arns" {
  description = "Alarm key to alarm ARN, for a composite alarm. Empty when alarms are off."
  type        = map(string)
  value       = module.alarms.alarm_arns
}
