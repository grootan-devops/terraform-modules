output "alarm_arns" {
  description = "Map of alarm key to alarm ARN. Empty when alarms is empty."
  value = {
    for key, alarm in aws_cloudwatch_metric_alarm.this : key => alarm.arn
  }
}

output "alarm_names" {
  description = "Map of alarm key to alarm name (<application>-<environment>-<name>-<key>). Empty when alarms is empty."
  value = {
    for key, alarm in aws_cloudwatch_metric_alarm.this : key => alarm.alarm_name
  }
}

output "mute_rule_arns" {
  description = "Map of mute rule key to mute rule ARN. Empty when mute_rules is empty."
  value = {
    for key, rule in aws_cloudwatch_alarm_mute_rule.this : key => rule.arn
  }
}

output "mute_rule_names" {
  description = "Map of mute rule key to mute rule name (<application>-<environment>-<name>-<key>). Empty when mute_rules is empty."
  value = {
    for key, rule in aws_cloudwatch_alarm_mute_rule.this : key => rule.name
  }
}
