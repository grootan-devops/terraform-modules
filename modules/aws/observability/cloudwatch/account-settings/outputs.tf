output "log_policy_names" {
  description = "Label to the name of the log policy."
  type        = map(string)
  value       = { for key, policy in aws_cloudwatch_log_account_policy.this : key => policy.policy_name }
}

output "resource_explorer_view_arn" {
  description = "View that Resource Explorer creates for telemetry_enrichment. Null when off."
  type        = string
  value       = one(aws_observabilityadmin_telemetry_enrichment.this[*].aws_resource_explorer_managed_view_arn)
}

output "pipeline_arns" {
  description = "Pipeline name to its ARN."
  type        = map(string)
  value       = { for key, pipeline in aws_observabilityadmin_telemetry_pipeline.this : key => pipeline.arn }
}

output "s3_table_integration_arn" {
  description = "ARN of the S3 table integration. Null when off."
  type        = string
  value       = one(aws_observabilityadmin_s3_table_integration.this[*].arn)
}

output "s3_table_bucket_arn" {
  description = "ARN of the table bucket with the logs. Null when off."
  type        = string
  value       = one(aws_observabilityadmin_s3_table_integration.this[*].destination_table_bucket_arn)
}

output "role_arns" {
  description = "Roles that this module creates: s3-tables and pipeline-<name>."
  type        = map(string)
  value       = { for key, role in module.role : key => role.arn }
}

output "alarm_arns" {
  description = "Alarm key to alarm ARN. Empty when alarms.create is false."
  type        = map(string)
  value       = module.alarms.alarm_arns
}
