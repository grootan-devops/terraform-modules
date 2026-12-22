output "id" {
  description = "ARN of the Security Hub V2 account resource when account.create is true, else null. The resource has no separate ID attribute."
  value       = one(aws_securityhub_account_v2.this[*].arn)
}

output "arn" {
  description = "ARN of the Security Hub V2 account resource when account.create is true, else null."
  value       = one(aws_securityhub_account_v2.this[*].arn)
}

output "name" {
  description = "Rendered base name application-environment-name, used in the Name tag."
  value       = local.rendered_name
}

output "aggregator_arn" {
  description = "ARN of the Security Hub V2 aggregator, or null when aggregator.create is false."
  value       = one(aws_securityhub_aggregator_v2.this[*].arn)
}

output "aggregation_region" {
  description = "Region where findings are aggregated, read back from the aggregator, or null when aggregator.create is false."
  value       = one(aws_securityhub_aggregator_v2.this[*].aggregation_region)
}

output "feature_statuses" {
  description = "Map of feature name to feature_status."
  value       = { for key, feature in aws_securityhub_feature_v2.this : key => feature.feature_status }
}

output "automation_rule_arns" {
  description = "Map of automation rule name to rule ARN."
  value       = { for key, rule in aws_securityhub_automation_rule_v2.this : key => rule.arn }
}

output "connector_arns" {
  description = "Map of connector name to connector ARN."
  value       = { for key, connector in aws_securityhub_connector_v2.this : key => connector.arn }
}

output "connector_ids" {
  description = "Map of connector name to connector ID."
  value       = { for key, connector in aws_securityhub_connector_v2.this : key => connector.connector_id }
}

output "connector_auth_urls" {
  description = "Map of Jira Cloud connector name to the OAuth URL the customer opens to authorize the connector. Sensitive."
  value = {
    for key, connector in aws_securityhub_connector_v2.this : key => try(connector.connector_provider[0].jira_cloud[0].auth_url, null)
    if var.connectors[key].connector_provider.jira_cloud != null
  }
  sensitive = true
}

output "connector_health" {
  description = "Map of connector name to health.connector_status (for example PENDING_AUTHORIZATION until the OAuth flow completes)."
  value       = { for key, connector in aws_securityhub_connector_v2.this : key => try(connector.health[0].connector_status, null) }
}

output "kms_key_arn" {
  description = "ARN of the caller's KMS key (kms_key_arn), read back from KMS. Never null."
  value       = data.aws_kms_key.this.arn
}
