locals {
  rendered_name = "${var.application}-${var.environment}-${var.name}"
  vault_name    = var.existing_vault == null ? aws_backup_vault.this[0].name : element(split(":", var.existing_vault.arn), 6)
  vault_arn     = var.existing_vault == null ? aws_backup_vault.this[0].arn : var.existing_vault.arn
  needs_role    = length(var.plans) + length(var.restore_tests) > 0
  role_arn      = var.role != null ? var.role.arn : one(module.role[*].arn)
  policy_prefix = "arn:${data.aws_partition.current.partition}:iam::aws:policy/"
  underscored   = replace(local.rendered_name, "-", "_")

  governance_tags = {
    Application = var.application
    Environment = var.environment
    Name        = local.rendered_name
    ManagedBy   = "Terraform"
  }

  tags = merge(var.tags, local.governance_tags)

  new_vault_name = length(local.rendered_name) > 50 ? "${substr(local.rendered_name, 0, 44)}-${substr(md5(local.rendered_name), 0, 5)}" : local.rendered_name
  plan_names     = { for key in keys(var.plans) : key => length("${local.rendered_name}-${key}") > 50 ? "${substr("${local.rendered_name}-${key}", 0, 44)}-${substr(md5("${local.rendered_name}-${key}"), 0, 5)}" : "${local.rendered_name}-${key}" }

  can_be_continuous = {
    for key, plan in var.plans : key => {
      for name, schedule in plan.schedules : name => schedule.keep_days
      if var.include_s3 && !anytrue([for other in values(plan.schedules) : coalesce(other.continuous, false)]) && schedule.continuous == null && schedule.keep_days <= 35 && schedule.cold_after_days == null && !schedule.air_gapped
    }
  }
  continuous_schedules = { for key, days in local.can_be_continuous : key => length(days) == 0 ? "" : [for name, value in days : name if value == max(values(days)...)][0] }

  crons = {
    for key, times in merge(
      merge([for plan_key, plan in var.plans : { for name, schedule in plan.schedules : "${plan_key}/${name}" => { every = schedule.every, at = schedule.at, on_weekday = schedule.on_weekday, on_day = schedule.on_day, in_month = schedule.in_month, cron = schedule.cron } }]...),
      { for name, test in var.restore_tests : "test/${name}" => { every = test.every, at = test.at, on_weekday = test.on_weekday, on_day = test.on_day, in_month = 1, cron = null } },
      ) : key => times.cron != null ? times.cron : {
      hour  = "cron(${tonumber(split(":", times.at)[1])} * * * ? *)"
      day   = "cron(${tonumber(split(":", times.at)[1])} ${tonumber(split(":", times.at)[0])} * * ? *)"
      week  = "cron(${tonumber(split(":", times.at)[1])} ${tonumber(split(":", times.at)[0])} ? * ${times.on_weekday} *)"
      month = "cron(${tonumber(split(":", times.at)[1])} ${tonumber(split(":", times.at)[0])} ${times.on_day} * ? *)"
      year  = "cron(${tonumber(split(":", times.at)[1])} ${tonumber(split(":", times.at)[0])} ${times.on_day} ${times.in_month} ? *)"
    }[times.every]
  }

  selections = merge(
    { for key, plan in var.plans : "${key}-arns" => merge(plan.resources, { plan = key, tags = {}, tags_like = {} }) if length(plan.resources.arns) > 0 },
    { for key, plan in var.plans : "${key}-tags" => merge(plan.resources, { plan = key, arns = ["*"] }) if length(plan.resources.tags) + length(plan.resources.tags_like) > 0 },
  )

  role_policies = concat(
    ["${local.policy_prefix}service-role/AWSBackupServiceRolePolicyForBackup"],
    length(var.restore_tests) > 0 ? ["${local.policy_prefix}service-role/AWSBackupServiceRolePolicyForRestores"] : [],
    var.include_s3 ? ["${local.policy_prefix}AWSBackupServiceRolePolicyForS3Backup"] : [],
    var.include_s3 && length(var.restore_tests) > 0 ? ["${local.policy_prefix}AWSBackupServiceRolePolicyForS3Restore"] : [],
    var.managed_policy_arns,
  )

  role_statements = merge(
    var.encryption == "customer_key" ? {
      use-key = {
        statements = {
          UseVaultKey = {
            actions   = ["kms:Decrypt", "kms:DescribeKey", "kms:GenerateDataKey"]
            resources = [data.aws_kms_key.this[0].arn]
          }
          GrantVaultKey = {
            actions   = ["kms:CreateGrant"]
            resources = [data.aws_kms_key.this[0].arn]
            conditions = [
              { test = "Bool", variable = "kms:GrantIsForAWSResource", values = ["true"] },
              { test = "StringLike", variable = "kms:ViaService", values = ["backup.*.amazonaws.com"] },
              { test = "ForAnyValue:StringEquals", variable = "kms:EncryptionContextKeys", values = ["aws:backup:backup-vault"] },
            ]
          }
        }
      }
    } : {},
    {
      for name, key in { use-air-gapped-key = var.air_gapped_vault == null ? null : var.air_gapped_vault.kms_key } : name => {
        statements = {
          UseAirGappedKey = {
            actions    = ["kms:Decrypt", "kms:DescribeKey", "kms:Encrypt", "kms:GenerateDataKey", "kms:GenerateDataKeyWithoutPlaintext", "kms:ReEncryptFrom", "kms:ReEncryptTo"]
            resources  = [key.arn]
            conditions = [{ test = "StringLike", variable = "kms:ViaService", values = ["backup.*.amazonaws.com"] }]
          }
          GrantAirGappedKey = {
            actions   = ["kms:CreateGrant"]
            resources = [key.arn]
            conditions = [
              { test = "Bool", variable = "kms:GrantIsForAWSResource", values = ["true"] },
              { test = "StringLike", variable = "kms:ViaService", values = ["backup.*.amazonaws.com"] },
            ]
          }
        }
      } if key != null
    },
  )

  vault_statements = concat(
    var.stop_manual_deletion && !var.force_delete ? [{
      Sid       = "StopManualDeletion"
      Effect    = "Deny"
      Principal = { AWS = "*" }
      Action    = ["backup:DeleteRecoveryPoint", "backup:UpdateRecoveryPointLifecycle"]
      Resource  = "*"
      Condition = { ArnNotLike = { "aws:PrincipalArn" = concat(["arn:${data.aws_partition.current.partition}:iam::*:role/aws-service-role/backup.amazonaws.com/*"], var.may_delete) } }
    }] : [],
    [for key, from in var.accept_copies_from : {
      Sid       = "AcceptCopies${replace(title(replace(key, "-", " ")), " ", "")}"
      Effect    = "Allow"
      Principal = { AWS = from.account_id != null ? "arn:${data.aws_partition.current.partition}:iam::${from.account_id}:root" : "*" }
      Action    = ["backup:CopyIntoBackupVault"]
      Resource  = "*"
      Condition = from.organization_id == null ? {} : { StringEquals = { "aws:PrincipalOrgID" = from.organization_id } }
    }],
  )

  legal_holds = {
    for key, hold in var.legal_holds : key => {
      Title       = coalesce(hold.title, "${local.rendered_name}-${key}")
      Description = hold.description
      RecoveryPointSelection = merge(
        { for name, arns in { ResourceIdentifiers = hold.resource_arns } : name => sort(arns) if length(arns) > 0 },
        { for name, vaults in { VaultNames = length(hold.vault_names) > 0 ? sort(hold.vault_names) : [local.vault_name] } : name => vaults if length(hold.resource_arns) == 0 },
        { for name, days in { DateRange = hold.made_between } : name => { FromDate = "${days.from}T00:00:00Z", ToDate = "${days.to}T23:59:59Z" } if days != null },
      )
      Tags = [for name, value in merge(local.tags, { Name = "${local.rendered_name}-${key}" }) : { Key = name, Value = value }]
    }
  }

  report_templates = {
    backups    = "BACKUP_JOB_REPORT"
    copies     = "COPY_JOB_REPORT"
    restores   = "RESTORE_JOB_REPORT"
    compliance = "RESOURCE_COMPLIANCE_REPORT"
  }

  audit_controls = var.audit == null ? {} : { for control, settings in {
    BACKUP_RECOVERY_POINT_MINIMUM_RETENTION_CHECK   = { on = true, parameters = { requiredRetentionDays = tostring(var.audit.keep_days) } }
    BACKUP_LAST_RECOVERY_POINT_CREATED              = { on = true, parameters = { recoveryPointAgeUnit = "hours", recoveryPointAgeValue = tostring(var.audit.last_backup_hours) } }
    BACKUP_RESOURCES_PROTECTED_BY_BACKUP_PLAN       = { on = var.audit.in_a_plan, parameters = {} }
    BACKUP_RECOVERY_POINT_ENCRYPTED                 = { on = var.audit.encrypted, parameters = {} }
    BACKUP_RECOVERY_POINT_MANUAL_DELETION_DISABLED  = { on = var.audit.no_manual_deletion, parameters = { for name, arns in { principalArnList = join(", ", slice(var.may_delete, 0, min(5, length(var.may_delete)))) } : name => arns if length(var.may_delete) > 0 } }
    BACKUP_RESOURCES_PROTECTED_BY_BACKUP_VAULT_LOCK = { on = var.audit.locked, parameters = {} }
    BACKUP_RESOURCES_PROTECTED_BY_CROSS_REGION      = { on = var.audit.other_region, parameters = {} }
    BACKUP_RESOURCES_PROTECTED_BY_CROSS_ACCOUNT     = { on = var.audit.other_account, parameters = {} }
  } : control => settings.parameters if settings.on }

  audit_scope = var.audit == null ? [] : [for scope in [{ tags = var.audit.only_tags, types = var.audit.only_types }] : scope if length(scope.tags) + length(scope.types) > 0]

  audit_scoped_controls = [
    "BACKUP_LAST_RECOVERY_POINT_CREATED",
    "BACKUP_RESOURCES_PROTECTED_BY_BACKUP_PLAN",
    "BACKUP_RESOURCES_PROTECTED_BY_BACKUP_VAULT_LOCK",
    "BACKUP_RESOURCES_PROTECTED_BY_CROSS_REGION",
    "BACKUP_RESOURCES_PROTECTED_BY_CROSS_ACCOUNT",
  ]

  copy_labels     = distinct(flatten([for plan_key, plan in var.plans : [for name, schedule in plan.schedules : [for label in keys(schedule.copy_to) : "${plan_key}_${name}_${label}"]]]))
  copies_by_label = merge(flatten([for plan_key, plan in var.plans : [for name, schedule in plan.schedules : { for label, copy in schedule.copy_to : "${plan_key}_${name}_${label}" => copy.vault_arn }]])...)

  alarm_metrics = merge(
    {
      failed_backups     = { metric = "NumberOfBackupJobsFailed", dimensions = { BackupVaultName = local.vault_name }, text = "Backups into vault ${local.rendered_name} failed. Look at the job in AWS Backup: mostly a right of the role, the policy of the key, or a resource that cannot be backed up now." }
      late_backups       = { metric = "NumberOfBackupJobsExpired", dimensions = { BackupVaultName = local.vault_name }, text = "Backups into vault ${local.rendered_name} did not start in time. Raise start_within_minutes, or choose another time." }
      failed_deletions   = { metric = "NumberOfRecoveryPointsExpired", dimensions = { BackupVaultName = local.vault_name }, text = "Old backups in vault ${local.rendered_name} could not be deleted and cost money. Look at the rights of the role, and delete them by hand." }
      incomplete_backups = { metric = "NumberOfRecoveryPointsPartial", dimensions = { BackupVaultName = local.vault_name }, text = "Backups in vault ${local.rendered_name} are not complete. Look at the message of the job, repair the source and make a backup by hand." }
    },
    { for label in local.copy_labels : "failed_copies_${label}" => { metric = "NumberOfCopyJobsFailed", dimensions = { BackupVaultName = element(split(":", local.copies_by_label[label]), 6) }, text = "Copies to ${local.copies_by_label[label]} failed. Look at the policy and the key of that vault, and at its lock." } },
    { for name, test in var.restore_tests : "failed_restore_${name}" => { metric = "NumberOfRestoreJobsFailed", dimensions = { ResourceType = test.resource_type }, text = "The restore test ${name} failed: a backup of ${test.resource_type} may not work when you need it. Look at the restore job and at settings of the test." } },
  )

  alarm_keys = concat(["failed_backups", "failed_deletions", "incomplete_backups", "late_backups"], [for label in local.copy_labels : "failed_copies_${label}"], [for name in keys(var.restore_tests) : "failed_restore_${name}"])

  alarms = {
    for key in local.alarm_keys : key => {
      description         = local.alarm_metrics[key].text
      namespace           = "AWS/Backup"
      metric_name         = local.alarm_metrics[key].metric
      dimensions          = local.alarm_metrics[key].dimensions
      statistic           = "Sum"
      period              = 3600
      evaluation_periods  = 1
      datapoints_to_alarm = 1
      comparison_operator = "GreaterThanOrEqualToThreshold"
      threshold           = lookup(var.alarms.thresholds, key, 1)
      treat_missing_data  = "notBreaching"
    } if var.alarms.create && !contains(var.alarms.disabled, key)
  }

  alert_patterns = {
    backup_failed = { "detail-type" = ["Backup Job State Change"], detail = { state = ["FAILED", "ABORTED", "EXPIRED"], backupVaultName = [local.vault_name] } }
    copy_failed   = { "detail-type" = ["Copy Job State Change"], detail = { state = ["FAILED"], sourceBackupVaultArn = [local.vault_arn] } }
    vault_changed = { "detail-type" = ["Backup Vault State Change"], detail = { backupVaultName = [local.vault_name] } }
  }
}
