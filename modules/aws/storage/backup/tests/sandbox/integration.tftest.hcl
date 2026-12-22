# Sandbox integration test. It creates real resources: run it only in a sandbox account with
#   terraform test -test-directory=tests/sandbox \
#     -var kms_key_arn=<symmetric customer managed key arn in this Region> \
#     -var rsa_kms_key_arn=<RSA_2048 ENCRYPT_DECRYPT customer managed key arn in this Region> \
#     -var topic_arn=<standard SNS topic arn whose policy lets backup.amazonaws.com publish> \
#     -var table_arn=<small DynamoDB table arn to back up and restore> \
#     -var copy_destination_vault_arn=<vault arn in another Region of this account>
# The keys (security/kms), the topic (integration/sns, publisher type backup, applied first), the
# table and the destination vault must already exist. The key policy needs the statements in the
# module README. A plain `terraform test` never reads this directory.
#
# Not covered here, to be checked by hand in the sandbox (README, Open items):
# - Alarm dimensions: after a backup job, run
#     aws cloudwatch list-metrics --namespace AWS/Backup
#   and confirm BackupVaultName on the job and recovery point metrics, the dimension of
#   NumberOfCopyJobsFailed (destination vault name) and of NumberOfRestoreJobsFailed (ResourceType).
# - Role and selection retry: if the first apply fails with an invalid IAM role on the selection
#   (IAM eventual consistency), re-run the apply and record it.
# - Notification ordering: apply once without the topic policy and confirm the notification
#   resource fails, then apply the policy and confirm a BACKUP_JOB_COMPLETED message arrives.
# - Compliance lock: only in a disposable account. mode = "compliance", grace_period_days = 3,
#   acknowledge_immutability = true; destroy within the grace period. A compliance lock left past
#   its grace period cannot be removed, and the vault cannot be deleted until its recovery points
#   expire.
# - A completed backup, copy and restore job (start on-demand jobs; schedules do not fire during a
#   test run) and the cleanup of restored resources (tag awsbackup-restore-test).

variable "rsa_kms_key_arn" {
  description = "Customer managed RSA_2048 key with usage ENCRYPT_DECRYPT, in this Region. The inline key check must reject it."
  type        = string
}

variable "topic_arn" {
  description = "Standard SNS topic in this account and Region whose policy lets backup.amazonaws.com publish."
  type        = string
}

variable "table_arn" {
  description = "Small DynamoDB table in this account and Region, used by the selection and the restore testing selection."
  type        = string
}

variable "copy_destination_vault_arn" {
  description = "Backup vault in another Region of this account that receives copies."
  type        = string
}

variables {
  application = "sbx"
  environment = "dev"
  name        = "backup-it"
}

run "rsa_key_rejected" {
  command = plan

  variables {
    kms_key_arn = var.rsa_kms_key_arn
  }

  expect_failures = [data.aws_kms_key.this]
}

run "vault_plan_selection_notifications" {
  command = apply

  variables {
    vault = {
      force_destroy = true
    }
    notifications = {
      create    = true
      topic_arn = var.topic_arn
    }
    selections = {
      table = {
        resources = [var.table_arn]
      }
    }
    alarms = {
      create        = true
      sns_topic_arn = var.topic_arn
    }
  }

  assert {
    condition     = aws_backup_vault.this["this"].kms_key_arn == data.aws_kms_key.this.arn
    error_message = "AWS must store the vault with the caller's key."
  }

  assert {
    condition     = alltrue([for rule in aws_backup_plan.this["this"].rule : rule.rule_name == "daily" && rule.lifecycle[0].delete_after == 35])
    error_message = "AWS must store the default daily rule with 35-day retention."
  }

  assert {
    condition     = aws_backup_selection.this["table"].iam_role_arn == output.role_arn
    error_message = "The selection must use the module's role."
  }

  assert {
    condition     = aws_backup_vault_notifications.this["this"].sns_topic_arn == var.topic_arn
    error_message = "AWS must store the vault notifications on the topic."
  }

  assert {
    condition     = length(output.alarm_arns) == 4
    error_message = "The four vault alarms must exist."
  }
}

run "governance_lock" {
  command = apply

  variables {
    vault = {
      force_destroy = true
    }
    vault_lock = {
      create             = true
      min_retention_days = 1
      max_retention_days = 35
    }
    selections = {
      table = {
        resources = [var.table_arn]
      }
    }
  }

  assert {
    condition     = aws_backup_vault_lock_configuration.this["this"].min_retention_days == 1 && aws_backup_vault_lock_configuration.this["this"].max_retention_days == 35 && aws_backup_vault_lock_configuration.this["this"].changeable_for_days == null
    error_message = "AWS must store a governance lock with the given retention bounds."
  }
}

run "cross_region_copy" {
  command = apply

  variables {
    vault = {
      force_destroy = true
    }
    plan = {
      rules = {
        daily = {
          lifecycle = { delete_after = 7 }
          copy_actions = {
            dr = {
              destination_vault_arn = var.copy_destination_vault_arn
              lifecycle             = { delete_after = 7 }
            }
          }
        }
      }
    }
    selections = {
      table = {
        resources = [var.table_arn]
      }
    }
    alarms = {
      create        = true
      sns_topic_arn = var.topic_arn
    }
  }

  assert {
    condition     = alltrue([for rule in aws_backup_plan.this["this"].rule : length(rule.copy_action) == 1 && one(rule.copy_action).destination_vault_arn == var.copy_destination_vault_arn])
    error_message = "AWS must store the copy action to the destination vault."
  }

  assert {
    condition     = contains(keys(output.alarm_arns), "copy_jobs_failed_dr")
    error_message = "The copy alarm must exist."
  }
}

run "restore_testing" {
  command = apply

  variables {
    vault = {
      force_destroy = true
    }
    selections = {
      table = {
        resources = [var.table_arn]
      }
    }
    restore_testing = {
      create                = true
      schedule              = "cron(0 8 ? * SUN *)"
      selection_window_days = 1
      selections = {
        table = {
          protected_resource_type = "DynamoDB"
          protected_resource_arns = [var.table_arn]
          validation_window_hours = 0
        }
      }
    }
  }

  assert {
    condition     = output.restore_testing_plan_arn != null && aws_backup_restore_testing_selection.this["table"].iam_role_arn == output.role_arn
    error_message = "AWS must store the restore testing plan and selection with the module's role."
  }
}
