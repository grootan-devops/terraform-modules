output "policy_arns" {
  description = "Label of each policy to its ARN. Pass it to policy in another call."
  type        = map(string)
  value       = local.policy_arns
}

output "system_arns" {
  description = "Label of each system to its ARN."
  type        = map(string)
  value       = { for key, system in aws_resiliencehubv2_system.this : key => system.arn }
}

output "service_arns" {
  description = "Label of each service to its ARN. For starting an assessment."
  type        = map(string)
  value       = { for key, service in aws_resiliencehubv2_service.this : key => service.arn }
}

output "role_arns" {
  description = "Label of each service to the ARN of the role that the module creates. A role in another account must trust it."
  type        = map(string)
  value       = { for key, role in module.role : key => role.arn }
}

output "failure_test_ids" {
  description = "Label of each failure test to the ID of its experiment template. Needed to start it."
  type        = map(string)
  value       = { for key, test in aws_fis_experiment_template.this : key => test.id }
}

output "failure_test_role_arns" {
  description = "Label of each failure test to the ARN of the role that the module creates. A role in another account must trust it, and an EKS cluster must know it."
  type        = map(string)
  value       = { for key, role in module.failure_test_role : key => role.arn }
}

output "failure_test_statements" {
  description = "Label of each failure test to the IAM statements that its actions need. Pass them to inline_policies of security/iam/role for the role in another account."
  type        = map(map(object({ actions = list(string), resources = list(string), conditions = list(object({ test = string, variable = string, values = list(string) })) })))
  value       = local.failure_test_statements
}

output "failure_test_log_group_name" {
  description = "Log group with the steps of the failure tests. Null without tests or logs."
  type        = string
  value       = one(module.failure_test_logs[*].name)
}

output "alarm_arns" {
  description = "Alarm key to alarm ARN. Empty when alarms.create is false."
  type        = map(string)
  value       = module.alarms.alarm_arns
}

output "alert_rule_arns" {
  description = "Alert and event, such as team/test, to the ARN of the EventBridge rule."
  type        = map(string)
  value       = { for key, rule in aws_cloudwatch_event_rule.alert : key => rule.arn }
}
