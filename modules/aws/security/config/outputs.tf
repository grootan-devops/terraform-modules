output "id" {
  description = "Name of the recorder. Null without create_recorder."
  type        = string
  value       = one(aws_config_configuration_recorder.this[*].name)
  depends_on  = [aws_config_configuration_recorder_status.this]
}

output "role_arn" {
  description = "ARN of the role of the recorder, for the policy of the bucket and the key. Null without create_recorder."
  type        = string
  value       = var.create_recorder ? (var.role != null ? var.role.arn : module.role[0].arn) : null
  depends_on  = [module.role]
}

output "rule_arns" {
  description = "Name of each rule that is on, from resources and rules, to its ARN."
  type        = map(string)
  value       = merge({ for key, rule in aws_config_config_rule.catalog : key => rule.arn }, { for key, rule in aws_config_config_rule.own : key => rule.arn })
}

output "waiting_rules" {
  description = "Rules of your services that are off, because they need a value: name to the parameters to give in resources[*].parameters."
  type        = map(list(string))
  value       = local.waiting_rules
}

output "missing_rules" {
  description = "Rules of your services that AWS does not have in this Region."
  type        = list(string)
  value       = local.missing_rules
}

output "conformance_pack_arns" {
  description = "Name of each conformance pack to its ARN."
  type        = map(string)
  value       = { for key, pack in aws_config_conformance_pack.this : key => pack.arn }
}

output "organization_rule_arns" {
  description = "Name of each rule of the organization to its ARN."
  type        = map(string)
  value       = merge({ for key, rule in aws_config_organization_managed_rule.this : key => rule.arn }, { for key, rule in aws_config_organization_custom_policy_rule.this : key => rule.arn }, { for key, rule in aws_config_organization_custom_rule.this : key => rule.arn })
}

output "aggregator_arn" {
  description = "ARN of the aggregator. Null without one."
  type        = string
  value       = one(aws_config_configuration_aggregator.this[*].arn)
}

output "azure_connector_arns" {
  description = "Label of each Azure connector to its ARN, for Security Hub."
  type        = map(string)
  value       = { for key, connector in aws_config_connector.azure : key => connector.arn }
}

output "alert_rule_arns" {
  description = "Label of each alert to the ARN of its EventBridge rule. Use it in the policy of the SNS topic."
  type        = map(string)
  value       = { for key, rule in aws_cloudwatch_event_rule.alert : key => rule.arn }
}
