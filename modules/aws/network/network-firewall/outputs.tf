output "id" {
  description = "ID of the firewall (its ARN)."
  value       = aws_networkfirewall_firewall.this.id
}

output "arn" {
  description = "ARN of the firewall."
  value       = aws_networkfirewall_firewall.this.arn
}

output "name" {
  description = "Name of the firewall (<application>-<environment>-<name>). This is the FirewallName dimension of the AWS/NetworkFirewall metrics."
  value       = aws_networkfirewall_firewall.this.name
}

output "kms_key_arn" {
  description = "ARN of the caller's KMS key that encrypts the firewall, policy, rule groups and module log groups, read back from KMS."
  value       = data.aws_kms_key.this.arn
}

output "endpoint_ids" {
  description = "Map of Availability Zone name to the firewall endpoint ID (vpce-...) in that AZ. Use it as vpc_endpoint_id in each AZ's route tables. Known after apply."
  value = {
    for state in flatten(aws_networkfirewall_firewall.this.firewall_status[*].sync_states) :
    state.availability_zone => one(state.attachment[*].endpoint_id)
  }
}

output "policy_arn" {
  description = "ARN of the firewall policy."
  value       = aws_networkfirewall_firewall_policy.this.arn
}

output "rule_group_arns" {
  description = "Map of rule_groups key to the ARN of the rule group the module created."
  value       = { for k, g in aws_networkfirewall_rule_group.this : k => g.arn }
}

output "log_group_arns" {
  description = "Map of log type (ALERT, FLOW, TLS) to the ARN of the CloudWatch Logs log group the module created. Empty when no destination uses CloudWatchLogs or logging is off."
  value       = { for k, lg in aws_cloudwatch_log_group.this : k => lg.arn }
}

output "alarm_arns" {
  description = "Map of alarm key to alarm ARN. Empty when alarms are off."
  value       = { for k, a in aws_cloudwatch_metric_alarm.this : k => a.arn }
}
