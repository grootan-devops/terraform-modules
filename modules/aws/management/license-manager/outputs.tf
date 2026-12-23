output "license_arns" {
  description = "Label of each license to its ARN. For launch templates, and for shares of security/ram."
  type        = map(string)
  value       = { for key, license in aws_licensemanager_license_configuration.this : key => license.arn }
}

output "grant_arns" {
  description = "Label of each grant to its ARN. The other account passes it to accept_grants."
  type        = map(string)
  value       = { for key, grant in aws_licensemanager_grant.this : key => grant.arn }
}

output "alarm_arns" {
  description = "Alarm key to alarm ARN. Empty when alarms.create is false."
  type        = map(string)
  value       = module.alarms.alarm_arns
}

output "alert_rule_arns" {
  description = "Alert and event, such as team/expired, to the ARN of the EventBridge rule."
  type        = map(string)
  value       = { for key, rule in aws_cloudwatch_event_rule.alert : key => rule.arn }
}
