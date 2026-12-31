output "id" {
  description = "Name of the vault."
  type        = string
  value       = local.vault_name
}

output "arn" {
  description = "ARN of the vault, for copy_to[*].vault_arn of another call."
  type        = string
  value       = local.vault_arn
  depends_on  = [aws_backup_vault_policy.this]
}

output "plan_ids" {
  description = "Name of each plan to its ID, for backup.plan_id of modules such as database/dsql and storage/s3/standard."
  type        = map(string)
  value       = { for key, plan in aws_backup_plan.this : key => plan.id }
}

output "plan_arns" {
  description = "Name of each plan to its ARN."
  type        = map(string)
  value       = { for key, plan in aws_backup_plan.this : key => plan.arn }
}

output "role_arn" {
  description = "ARN of the role that makes the backups, for backup.role_arn of the same modules and the policy of other keys. Null without plans and restore tests."
  type        = string
  value       = local.role_arn
  depends_on  = [module.role]
}

output "air_gapped_vault_arn" {
  description = "ARN of the air-gapped vault, to share it with security/ram. Null without one."
  type        = string
  value       = one(aws_backup_logically_air_gapped_vault.this[*].arn)
}

output "reports_role_arn" {
  description = "ARN of the role with which AWS writes the reports, for the policy of the bucket. It waits for the report plans, because AWS makes the role with the first one. Null without reports."
  type        = string
  value       = var.reports == null ? null : "arn:${data.aws_partition.current.partition}:iam::${data.aws_caller_identity.current.account_id}:role/aws-service-role/reports.backup.amazonaws.com/AWSServiceRoleForBackupReports"
  depends_on  = [aws_backup_report_plan.this]
}

output "alarm_arns" {
  description = "Alarm key to alarm ARN, for a composite alarm. Empty when alarms are off."
  type        = map(string)
  value       = module.alarms.alarm_arns
}

output "alert_rule_arns" {
  description = "Label of each alert to the ARN of its EventBridge rule. Use it in the policy of the SNS topic."
  type        = map(string)
  value       = { for key, rule in aws_cloudwatch_event_rule.alert : key => rule.arn }
}
