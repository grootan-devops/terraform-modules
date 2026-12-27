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

run "setup_reports_bucket" {
  state_key = "reports"

  module {
    source = "../s3/standard"
  }

  variables {
    encryption    = "aws_key"
    force_destroy = true
  }
}

run "vault_and_plans" {
  variables {
    kms_key_arn  = run.setup_kms.arn
    force_delete = true

    plans = {
      sbx = {
        schedules = { daily = {}, monthly = { every = "month", keep_days = 365, cold_after_days = 30 } }

        resources = {
          tags             = { Backup = "backup-sbx-nothing" }
          tags_like        = { Team = "backup-sbx-*" }
          arns             = ["arn:aws:dynamodb:*:*:table/backup-sbx-*"]
          except_tags      = { Environment = "test" }
          except_tags_like = { Purpose = "scratch*" }
        }
      }
    }

    restore_tests = {
      orders = { resource_type = "DynamoDB", every = "month" }
      tagged = { resource_type = "DynamoDB", every = "month", tags = { Backup = "backup-sbx-nothing" }, except_tags = { Environment = "test" } }
    }

    air_gapped_vault = { min_days = 7, max_days = 35, kms_key = { arn = run.setup_kms.arn } }
    reports          = { bucket_name = run.setup_reports_bucket.name, regions = [split(":", run.setup_kms.arn)[3], "us-east-1", "eu-west-1"] }
    alarms           = { create = true }
  }

  assert {
    condition     = output.arn != null && output.plan_ids["sbx"] != "" && length(output.alarm_arns) == 6
    error_message = "AWS must accept the vault, the plan with two selections, the restore tests and the alarms."
  }

  assert {
    condition     = strcontains(output.air_gapped_vault_arn, ":backup-vault:") && aws_backup_logically_air_gapped_vault.this[0].encryption_key_arn == run.setup_kms.arn
    error_message = "AWS must encrypt the air-gapped vault with your key."
  }

  assert {
    condition     = length(aws_backup_report_plan.this) == 3 && alltrue([for plan in aws_backup_report_plan.this : startswith(plan.arn, "arn:")])
    error_message = "AWS must accept reports about several Regions."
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
