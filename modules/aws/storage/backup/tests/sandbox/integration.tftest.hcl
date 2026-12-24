provider "aws" {}

variables {
  application = "backup-sbx"
  environment = "dev"
  name        = "test"
}

run "setup_kms" {
  state_key = "kms"

  module {
    source = "../../security/kms"
  }

  variables {
    deletion_window_in_days = 7
  }
}

run "vault_and_plans" {
  variables {
    kms_key_arn  = run.setup_kms.arn
    force_delete = true

    plans = {
      sbx = {
        schedules = { daily = {}, monthly = { every = "month", keep_days = 365, cold_after_days = 30 } }
        resources = { tags = { Backup = "backup-sbx-nothing" }, arns = ["arn:aws:dynamodb:*:*:table/backup-sbx-*"] }
      }
    }

    restore_tests = { orders = { resource_type = "DynamoDB", every = "month" } }
    alarms        = { create = true }
  }

  assert {
    condition     = output.arn != null && output.plan_ids["sbx"] != "" && length(output.alarm_arns) == 5
    error_message = "AWS must accept the vault, the plan with two selections, the restore test and the alarms."
  }
}

run "policy_and_lock" {
  variables {
    kms_key_arn = run.setup_kms.arn
    lock        = { min_days = 1, max_days = 400 }
  }

  assert {
    condition     = length(aws_backup_vault_policy.this) == 1 && aws_backup_vault_lock_configuration.this[0].changeable_for_days == null
    error_message = "AWS must accept the policy, and a lock that can be removed again."
  }
}
