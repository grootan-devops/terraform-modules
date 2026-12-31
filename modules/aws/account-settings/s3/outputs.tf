output "storage_lens_arns" {
  description = "Label of each dashboard to its ARN. Empty without dashboards. Use it in the policy of the export bucket and in the key policy."
  type        = map(string)
  value       = { for key, dashboard in aws_s3control_storage_lens_configuration.this : key => dashboard.arn }
}

output "s3_tables_catalog_arn" {
  description = "ARN of the Glue catalog s3tablescatalog, for the IAM policies of people and roles that query the tables. Null when the module does not create it."
  type        = string
  value       = one(aws_glue_catalog.s3_tables[*].arn)
}

output "lake_formation_role_arn" {
  description = "ARN of the role that Lake Formation uses for the table buckets. The key policy of a table bucket with a customer key must allow it. Null without Lake Formation."
  type        = string
  value       = one(aws_lakeformation_resource.s3_tables[*].role_arn)
}

output "access_grants_instance_arn" {
  description = "ARN of the S3 Access Grants instance, for access_grants.instance_arn of storage/s3/standard and for security/ram. Null when it is off."
  type        = string
  value       = one(aws_s3control_access_grants_instance.this[*].access_grants_instance_arn)
}

output "access_grants_user_policy_json" {
  description = "IAM policy for a role that asks S3 Access Grants for access. What it gets is decided by the grants. Attach it with inline_policies of security/iam/role. Null when S3 Access Grants is off."
  type        = string
  value = one([for instance in aws_s3control_access_grants_instance.this : jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Sid      = "AskForAccess"
      Effect   = "Allow"
      Action   = ["s3:GetAccessGrantsInstanceForPrefix", "s3:GetDataAccess", "s3:ListCallerAccessGrants"]
      Resource = [instance.access_grants_instance_arn]
    }]
  })])
}

output "alert_rule_arns" {
  description = "Label of each alert to the ARN of its EventBridge rule. Use it in the policy of the SNS topic."
  type        = map(string)
  value       = { for key, rule in aws_cloudwatch_event_rule.alert : key => rule.arn }
}
