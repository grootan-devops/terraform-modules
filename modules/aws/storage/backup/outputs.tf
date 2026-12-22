output "id" {
  description = "Name of the backup vault (created or existing)."
  value       = local.vault_name
}

output "arn" {
  description = "ARN of the backup vault (created or existing)."
  value       = local.vault_arn
}

output "name" {
  description = "Name of the backup vault (created or existing)."
  value       = local.vault_name
}

output "vault_arn" {
  description = "ARN of the backup vault (created or existing). Pass it to integration/sns publishers for vault notifications."
  value       = local.vault_arn
}

output "backup_plan_arn" {
  description = "ARN of the backup plan. null when plan.create = false."
  value       = one(values(aws_backup_plan.this)[*].arn)
}

output "role_arn" {
  description = "ARN of the service role used by the backup and restore testing selections: the created role, role.arn, or null when no role is created or given."
  value       = local.role_arn
}

output "kms_key_arn" {
  description = "ARN of the caller's KMS key that encrypts the vault, read back from KMS. Never null."
  value       = data.aws_kms_key.this.arn
}

output "restore_testing_plan_arn" {
  description = "ARN of the restore testing plan. null when restore_testing.create = false."
  value       = one(values(aws_backup_restore_testing_plan.this)[*].arn)
}

output "alarm_arns" {
  description = "Map of alarm key to alarm ARN. Empty when alarms.create = false."
  value       = module.alarms.alarm_arns
}
