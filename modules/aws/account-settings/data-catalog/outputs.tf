output "id" {
  description = "ID of the Data Catalog, which is the account ID. It is ready when the settings are, so a database that waits for it is encrypted."
  type        = string
  value       = aws_glue_data_catalog_encryption_settings.this.id
  depends_on  = [aws_lakeformation_data_lake_settings.this, aws_glue_resource_policy.this]
}

output "arn" {
  description = "ARN of the Data Catalog of this Region, arn:aws:glue:<region>:<account>:catalog, for policies of roles."
  type        = string
  value       = "${local.glue_arn}:catalog"
}

output "encryption_role_arn" {
  description = "ARN of the role with which Glue uses the key of the catalog. A key policy that names single roles must allow it. Null when encryption_role is off or no customer key is used."
  type        = string
  value       = local.encryption_role_arn
}

output "user_policy_json" {
  description = "IAM policy with the rights on keys that a user of the catalog still needs: reading passwords of connections, and the key of the catalog when encryption_role is off. For roles of analytics/glue and analytics/athena. Null when nothing is needed."
  type        = string
  value       = length(local.user_statements) == 0 ? null : jsonencode({ Version = "2012-10-17", Statement = local.user_statements })
}

output "identity_center_application_arn" {
  description = "ARN of the application that Lake Formation has in IAM Identity Center. Null without identity_center."
  type        = string
  value       = one(aws_lakeformation_identity_center_configuration.this[*].application_arn)
}

output "alert_rule_arns" {
  description = "Label of each alert to the ARN of its EventBridge rule. Use it in the policy of the SNS topic."
  type        = map(string)
  value       = { for key, rule in aws_cloudwatch_event_rule.alert : key => rule.arn }
}
