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
    include_s3   = true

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
    condition     = [for rule in aws_backup_plan.this["sbx"].rule : rule.rule_name if rule.enable_continuous_backup] == ["daily"]
    error_message = "AWS must accept continuous backups next to a monthly one."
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

run "legal_hold" {
  variables {
    kms_key_arn = run.setup_kms.arn
    lock        = { min_days = 1, max_days = 400 }

    legal_holds = {
      vault  = { description = "Sandbox test of a hold for a vault" }
      orders = { description = "Sandbox test of a hold for a table", resource_arns = [replace(run.setup_kms.arn, "/:kms:([^:]+):([0-9]+):.*/", ":dynamodb:$1:$2:table/backup-sbx-none")], made_between = { from = "2026-01-01", to = "2026-01-31" } }
    }
  }

  assert {
    condition     = alltrue([for hold in aws_cloudcontrolapi_resource.legal_hold : contains(["CREATING", "ACTIVE"], jsondecode(hold.properties).Status)])
    error_message = "AWS must accept both holds."
  }
}

run "legal_hold_changed" {
  variables {
    kms_key_arn = run.setup_kms.arn
    lock        = { min_days = 1, max_days = 400 }
    legal_holds = { vault = { description = "Sandbox test of a hold that replaces another" } }
  }

  assert {
    condition     = length(aws_cloudcontrolapi_resource.legal_hold) == 1 && startswith(aws_cloudcontrolapi_resource.legal_hold["vault"].id, "arn:")
    error_message = "AWS must take the new hold and release the old ones."
  }
}
