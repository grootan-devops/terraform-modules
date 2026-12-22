locals {
  rendered_name = "${var.application}-${var.environment}-${var.name}"

  # Vault and plan names: 2 to 50 characters of [A-Za-z0-9_-]. A longer rendered name keeps its
  # first 44 characters and adds - and 5 hex characters of the MD5 of the full name.
  backup_name = length(local.rendered_name) > 50 ? "${substr(local.rendered_name, 0, 44)}-${substr(md5(local.rendered_name), 0, 5)}" : local.rendered_name

  # Restore testing plan names allow only [A-Za-z0-9_] (1 to 50). The _restore suffix takes 8, so
  # the body is cut at 42: the first 36 characters, _, and the same 5-character hash.
  restore_name_base         = replace(local.rendered_name, "-", "_")
  restore_testing_plan_name = "${length(local.restore_name_base) > 42 ? "${substr(local.restore_name_base, 0, 36)}_${substr(md5(local.rendered_name), 0, 5)}" : local.restore_name_base}_restore"

  governance_tags = {
    Application = var.application
    Environment = var.environment
    Name        = local.rendered_name
    ManagedBy   = "Terraform"
  }

  tags = merge(var.tags, local.governance_tags)

  existing_vault_name = var.vault.create ? null : split(":", var.vault.arn)[6]

  vault_name = var.vault.create ? aws_backup_vault.this["this"].name : data.aws_backup_vault.existing["this"].name
  vault_arn  = var.vault.create ? aws_backup_vault.this["this"].arn : data.aws_backup_vault.existing["this"].arn

  # The role is needed only by backup selections and restore testing selections.
  create_role = var.role.create && (var.plan.create || var.restore_testing.create)
  role_arn    = var.role.create ? one(values(module.role)[*].arn) : var.role.arn

  role_managed_policy_arns = merge(
    { backup = "arn:${data.aws_partition.current.partition}:iam::aws:policy/service-role/AWSBackupServiceRolePolicyForBackup" },
    var.restore_testing.create ? { restores = "arn:${data.aws_partition.current.partition}:iam::aws:policy/service-role/AWSBackupServiceRolePolicyForRestores" } : {},
    var.role.s3 ? {
      s3_backup  = "arn:${data.aws_partition.current.partition}:iam::aws:policy/AWSBackupServiceRolePolicyForS3Backup"
      s3_restore = "arn:${data.aws_partition.current.partition}:iam::aws:policy/AWSBackupServiceRolePolicyForS3Restore"
    } : {},
  )

  role_kms_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Sid      = "UseVaultKey"
        Effect   = "Allow"
        Action   = ["kms:Decrypt", "kms:DescribeKey", "kms:GenerateDataKey"]
        Resource = data.aws_kms_key.this.arn
      },
      {
        Sid      = "CreateGrantForBackup"
        Effect   = "Allow"
        Action   = "kms:CreateGrant"
        Resource = data.aws_kms_key.this.arn
        Condition = {
          Bool                       = { "kms:GrantIsForAWSResource" = "true" }
          StringLike                 = { "kms:ViaService" = "backup.*.amazonaws.com" }
          "ForAnyValue:StringEquals" = { "kms:EncryptionContextKeys" = "aws:backup:backup-vault" }
        }
      },
    ]
  })

  # One destination per copy key; a variable validation keeps a key on one destination.
  copy_destinations = var.plan.create ? merge([
    for rule in values(var.plan.rules) : { for key, copy in rule.copy_actions : key => copy.destination_vault_arn }
  ]...) : {}

  alarm_definitions = merge(
    {
      backup_jobs_failed = {
        metric_name = "NumberOfBackupJobsFailed"
        dimensions  = tomap({ BackupVaultName = local.vault_name })
        description = "Backup jobs into vault ${local.vault_name} failed in the last hour. Open AWS Backup > Jobs, filter by this vault and state FAILED, read the status message (role permissions, KMS key policy, resource state or service opt-in), fix the cause and run an on-demand backup."
      }
      backup_jobs_expired = {
        metric_name = "NumberOfBackupJobsExpired"
        dimensions  = tomap({ BackupVaultName = local.vault_name })
        description = "Backup jobs into vault ${local.vault_name} expired before they started. Check the rule's start_window and completion_window against resource load and concurrent jobs, then run an on-demand backup."
      }
      recovery_points_expired = {
        metric_name = "NumberOfRecoveryPointsExpired"
        dimensions  = tomap({ BackupVaultName = local.vault_name })
        description = "Recovery points in vault ${local.vault_name} failed to delete at the end of their lifecycle. Open AWS Backup > Vaults > ${local.vault_name}, find recovery points in EXPIRED status, check the role and the vault access policy, and delete them manually."
      }
      recovery_points_partial = {
        metric_name = "NumberOfRecoveryPointsPartial"
        dimensions  = tomap({ BackupVaultName = local.vault_name })
        description = "Backups into vault ${local.vault_name} produced partial recovery points. Open AWS Backup > Jobs for the job's status message (often S3 objects that failed), fix the source and run an on-demand backup."
      }
    },
    {
      for key, arn in local.copy_destinations : "copy_jobs_failed_${key}" => {
        metric_name = "NumberOfCopyJobsFailed"
        dimensions  = tomap({ BackupVaultName = split(":", arn)[6] })
        description = "Copy jobs to ${arn} failed in the last hour. Open AWS Backup > Jobs > Copy jobs, read the status message (destination vault key policy, destination vault lock retention, or cold-tier recovery points that cannot be copied), fix it and start an on-demand copy."
      }
    },
    var.restore_testing.create ? {
      for key, selection in var.restore_testing.selections : "restore_jobs_failed_${key}" => {
        metric_name = "NumberOfRestoreJobsFailed"
        dimensions  = tomap({ ResourceType = selection.protected_resource_type })
        description = "Restore jobs for ${selection.protected_resource_type} (restore testing selection ${key}) failed in the last hour. Open AWS Backup > Restore testing > Jobs, read the status message, check restore_metadata_overrides and the role's restore permissions, and treat the recovery point as unproven until a restore succeeds."
      }
    } : {},
  )

  alarms = var.alarms.create ? {
    for key, alarm in local.alarm_definitions : key => {
      description         = alarm.description
      namespace           = "AWS/Backup"
      metric_name         = alarm.metric_name
      dimensions          = alarm.dimensions
      statistic           = "Sum"
      period              = 3600
      evaluation_periods  = 1
      comparison_operator = "GreaterThanOrEqualToThreshold"
      threshold           = lookup(var.alarms.thresholds, key, 1)
      treat_missing_data  = "notBreaching"
    } if !contains(var.alarms.disabled, key)
  } : {}
}
