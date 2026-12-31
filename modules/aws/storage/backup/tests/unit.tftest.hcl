variables {
  application = "shop"
  environment = "dev"
  name        = "main"
  kms_key_arn = "arn:aws:kms:eu-west-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"
}

mock_provider "aws" {
  mock_data "aws_partition" {
    defaults = { partition = "aws", dns_suffix = "amazonaws.com" }
  }

  mock_data "aws_region" {
    defaults = { region = "eu-west-1" }
  }

  mock_data "aws_caller_identity" {
    defaults = { account_id = "111122223333" }
  }

  mock_data "aws_kms_key" {
    defaults = { arn = "arn:aws:kms:eu-west-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e", key_state = "Enabled", enabled = true, key_usage = "ENCRYPT_DECRYPT", key_spec = "SYMMETRIC_DEFAULT", customer_master_key_spec = "SYMMETRIC_DEFAULT", key_manager = "CUSTOMER" }
  }

  mock_resource "aws_backup_vault" {
    defaults = { arn = "arn:aws:backup:eu-west-1:111122223333:backup-vault:mocked" }
  }

  mock_resource "aws_backup_logically_air_gapped_vault" {
    defaults = { arn = "arn:aws:backup:eu-west-1:111122223333:backup-vault:air" }
  }

  mock_resource "aws_backup_plan" {
    defaults = { id = "plan-0123", arn = "arn:aws:backup:eu-west-1:111122223333:backup-plan:plan-0123" }
  }

  mock_resource "aws_backup_framework" {
    defaults = { arn = "arn:aws:backup:eu-west-1:111122223333:framework:mocked" }
  }

  mock_resource "aws_iam_role" {
    defaults = { arn = "arn:aws:iam::111122223333:role/mocked" }
  }

  mock_resource "aws_cloudwatch_event_rule" {
    defaults = { arn = "arn:aws:events:eu-west-1:111122223333:rule/mocked" }
  }

  mock_resource "aws_cloudwatch_metric_alarm" {
    defaults = { arn = "arn:aws:cloudwatch:eu-west-1:111122223333:alarm:mocked" }
  }
}

run "only_a_vault" {
  command   = apply
  state_key = "vault"

  assert {
    condition     = aws_backup_vault.this[0].name == "shop-dev-main" && aws_backup_vault.this[0].kms_key_arn == "arn:aws:kms:eu-west-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e" && !aws_backup_vault.this[0].force_destroy
    error_message = "A vault with your key that keeps its backups."
  }

  assert {
    condition     = jsondecode(aws_backup_vault_policy.this[0].policy).Statement[0].Effect == "Deny" && contains(jsondecode(aws_backup_vault_policy.this[0].policy).Statement[0].Action, "backup:DeleteRecoveryPoint")
    error_message = "Nobody may delete backups by hand."
  }

  assert {
    condition     = length(aws_backup_plan.this) + length(aws_backup_selection.this) + length(module.role) + length(aws_backup_vault_lock_configuration.this) + length(aws_backup_logically_air_gapped_vault.this) + length(aws_backup_restore_testing_plan.this) + length(aws_backup_framework.this) + length(aws_backup_report_plan.this) + length(output.alarm_arns) + length(output.alert_rule_arns) == 0 && output.role_arn == null && output.air_gapped_vault_arn == null
    error_message = "Everything else is off."
  }
}

run "one_plan" {
  command   = apply
  state_key = "all"

  variables {
    plans = { daily = { resources = { tags = { Backup = "daily" } } } }
  }

  assert {
    condition     = one([for rule in aws_backup_plan.this["daily"].rule : rule if rule.rule_name == "daily"]).schedule == "cron(0 3 * * ? *)" && one([for rule in aws_backup_plan.this["daily"].rule : rule if rule.rule_name == "daily"]).schedule_expression_timezone == "Etc/UTC" && one([for rule in aws_backup_plan.this["daily"].rule : rule if rule.rule_name == "daily"]).lifecycle[0].delete_after == 35
    error_message = "A backup every day at 03:00 UTC, kept for 35 days."
  }

  assert {
    condition     = !one(aws_backup_plan.this["daily"].rule).enable_continuous_backup
    error_message = "Without include_s3 databases keep their own point-in-time recovery."
  }

  assert {
    condition     = jsonencode(tolist(aws_backup_selection.this["daily-tags"].resources)) == jsonencode(["*"]) && one(one(aws_backup_selection.this["daily-tags"].condition).string_equals).key == "aws:ResourceTag/Backup"
    error_message = "The tag selects the resources."
  }

  assert {
    condition     = length(module.role) == 1 && local.role_policies == ["arn:aws:iam::aws:policy/service-role/AWSBackupServiceRolePolicyForBackup"]
    error_message = "The role may only make backups."
  }

  assert {
    condition     = output.plan_ids == tomap({ daily = "plan-0123" }) && output.id == "shop-dev-main"
    error_message = "Other modules need the ID of the plan."
  }
}

run "every_feature" {
  command   = apply
  state_key = "all"

  variables {
    timezone           = "Europe/Berlin"
    lock               = { min_days = 7, max_days = 400 }
    may_delete         = ["arn:aws:iam::111122223333:role/break-glass"]
    accept_copies_from = { partner = { account_id = "444455556666" }, all = { organization_id = "o-abcdefghij" } }
    air_gapped_vault   = { min_days = 7, max_days = 60 }
    include_s3         = true
    windows_vss        = true
    malware_scan       = { scanner_role_arn = "arn:aws:iam::111122223333:role/scan" }
    plans = {
      main = {
        schedules = {
          hourly  = { every = "hour", at = "00:15", keep_days = 7 }
          daily   = { air_gapped = true, continuous = true, tags = { Level = "daily" } }
          weekly  = { every = "week", on_weekday = "SAT", at = "04:30", copy_to = { spare = { vault_arn = "arn:aws:backup:eu-central-1:444455556666:backup-vault:spare", keep_days = 120, cold_after_days = 30 } } }
          monthly = { every = "month", keep_days = 365, cold_after_days = 30, copy_to = { spare = { vault_arn = "arn:aws:backup:eu-central-1:444455556666:backup-vault:spare" } } }
          yearly  = { every = "year", on_day = 2, in_month = 12, keep_days = 400 }
          own     = { cron = "cron(0 5 ? * * *)" }
        }
        resources = { tags = { Backup = "yes", Team = "shop" }, arns = ["arn:aws:dynamodb:eu-west-1:111122223333:table/orders"], except = ["arn:aws:ec2:eu-west-1:111122223333:volume/vol-0123456789abcdef0"] }
      }
    }
    restore_tests = { orders = { resource_type = "DynamoDB", keep_hours = 2, settings = { encryptionType = "Default" } }, db = { resource_type = "RDS", every = "month", continuous = true } }
    audit         = { last_backup_hours = 26, locked = true }
    reports       = { bucket_name = "shop-dev-reports", about = ["backups", "compliance"], formats = ["CSV", "JSON"] }
    alarms        = { create = true, sns_topic_arn = "arn:aws:sns:eu-west-1:111122223333:alerts", disabled = ["late_backups"], thresholds = { failed_backups = 2 } }
    alerts        = { ops = { sns_topic_arn = "arn:aws:sns:eu-west-1:111122223333:alerts" }, audit = { sns_topic_arn = "arn:aws:sns:eu-west-1:111122223333:alerts", events = ["vault_changed"], enabled = false } }
  }

  assert {
    condition     = { for rule in aws_backup_plan.this["main"].rule : rule.rule_name => rule.schedule } == { hourly = "cron(15 * * * ? *)", daily = "cron(0 3 * * ? *)", weekly = "cron(30 4 ? * SAT *)", monthly = "cron(0 3 1 * ? *)", yearly = "cron(0 3 2 12 ? *)", own = "cron(0 5 ? * * *)" }
    error_message = "Each schedule must have the right cron expression."
  }

  assert {
    condition     = one(one([for rule in aws_backup_plan.this["main"].rule : rule if rule.rule_name == "weekly"]).copy_action).lifecycle[0].delete_after == 120 && one(one([for rule in aws_backup_plan.this["main"].rule : rule if rule.rule_name == "monthly"]).copy_action).lifecycle[0].delete_after == 365
    error_message = "A copy lives as long as the backup if nothing else is set."
  }

  assert {
    condition     = one(one([for rule in aws_backup_plan.this["main"].rule : rule if rule.rule_name == "daily"]).copy_action).destination_vault_arn == "arn:aws:backup:eu-west-1:111122223333:backup-vault:air" && one([for rule in aws_backup_plan.this["main"].rule : rule if rule.rule_name == "daily"]).target_vault_name == local.vault_name && one([for rule in aws_backup_plan.this["main"].rule : rule if rule.rule_name == "daily"]).enable_continuous_backup
    error_message = "The daily one stays in the normal vault, and a copy goes to the air-gapped vault."
  }

  assert {
    condition     = output.reports_role_arn == "arn:aws:iam::111122223333:role/aws-service-role/reports.backup.amazonaws.com/AWSServiceRoleForBackupReports"
    error_message = "The policy of the bucket needs the role that writes the reports."
  }

  assert {
    condition     = jsonencode(keys(aws_backup_selection.this)) == jsonencode(["main-arns", "main-tags"]) && length(one(aws_backup_selection.this["main-tags"].condition).string_equals) == 2
    error_message = "Tags and ARNs are two selections."
  }

  assert {
    condition     = aws_backup_vault_lock_configuration.this[0].changeable_for_days == null && aws_backup_vault_lock_configuration.this[0].min_retention_days == 7
    error_message = "Mode governance can be removed again."
  }

  assert {
    condition     = length(jsondecode(aws_backup_vault_policy.this[0].policy).Statement) == 3 && contains(jsondecode(aws_backup_vault_policy.this[0].policy).Statement[0].Condition.ArnNotLike["aws:PrincipalArn"], "arn:aws:iam::111122223333:role/break-glass")
    error_message = "The policy of the vault must have the exception and both senders."
  }

  assert {
    condition     = length(local.role_policies) == 4
    error_message = "The role needs the policies for restores and S3."
  }

  assert {
    condition     = aws_backup_restore_testing_plan.this["db"].name == "shop_dev_main_db" && aws_backup_restore_testing_selection.this["orders"].validation_window_hours == 2
    error_message = "Two restore tests."
  }

  assert {
    condition     = contains([for control in aws_backup_framework.this[0].control : control.name], "BACKUP_RESOURCES_PROTECTED_BY_BACKUP_VAULT_LOCK") && length(aws_backup_framework.this[0].control) == 6 && jsonencode(keys(aws_backup_report_plan.this)) == jsonencode(["backups", "compliance"])
    error_message = "Six checks and two reports."
  }

  assert {
    condition     = jsonencode(keys(output.alarm_arns)) == jsonencode(["failed_backups", "failed_copies_main_monthly_spare", "failed_copies_main_weekly_spare", "failed_deletions", "failed_restore_db", "failed_restore_orders", "incomplete_backups"])
    error_message = "An alarm for each copy and restore test."
  }

  assert {
    condition     = jsonencode(keys(output.alert_rule_arns)) == jsonencode(["audit", "ops"]) && aws_cloudwatch_event_rule.alert["audit"].state == "DISABLED"
    error_message = "Two alerts, one paused."
  }
}

run "cannot_be_undone" {
  command   = apply
  state_key = "vault"

  variables {
    lock = { mode = "compliance", grace_days = 5, cannot_be_undone = true }
  }

  assert {
    condition     = aws_backup_vault_lock_configuration.this[0].changeable_for_days == 5
    error_message = "After 5 days nobody can remove the lock."
  }
}

run "vault_that_exists" {
  command   = apply
  state_key = "existing"

  variables {
    existing_vault = { arn = "arn:aws:backup:eu-west-1:111122223333:backup-vault:shared" }
    plans          = { daily = { resources = { tags = { Backup = "daily" } } } }
  }

  assert {
    condition     = length(aws_backup_vault.this) + length(aws_backup_vault_policy.this) == 0 && one(aws_backup_plan.this["daily"].rule).target_vault_name == "shared" && output.id == "shared"
    error_message = "No second vault."
  }
}

run "own_role_and_aws_key" {
  command   = apply
  state_key = "role"

  variables {
    kms_key_arn = null
    encryption  = "aws_key"
    role        = { arn = "arn:aws:iam::111122223333:role/backup" }
    plans       = { daily = { resources = { tags = { Backup = "daily" } } } }
  }

  assert {
    condition     = length(module.role) == 0 && output.role_arn == "arn:aws:iam::111122223333:role/backup" && length(data.aws_kms_key.this) == 0
    error_message = "Your role and the key of AWS."
  }
}

run "vault_that_can_go" {
  command   = apply
  state_key = "gone"

  variables {
    force_delete = true
  }

  assert {
    condition     = aws_backup_vault.this[0].force_destroy && length(aws_backup_vault_policy.this) == 0
    error_message = "The policy must not block the deletion."
  }
}

run "long_name" {
  command   = apply
  state_key = "long"

  variables {
    name  = join("", [for index in range(60) : "a"])
    plans = { daily = { resources = { tags = { Backup = "daily" } } } }
  }

  assert {
    condition     = length(aws_backup_vault.this[0].name) <= 50 && length(aws_backup_plan.this["daily"].name) <= 50
    error_message = "Long names must be cut."
  }
}

run "tags_of_a_backup" {
  command = plan

  variables {
    tags  = { for index in range(40) : "k${index}" => "v" }
    plans = { x = { schedules = { d = { tags = { for index in range(6) : "own${index}" => "v" } } }, resources = { tags = { a = "b" } } } }
  }

  assert {
    condition     = length(one(aws_backup_plan.this["x"].rule).recovery_point_tags) == 10 && one(aws_backup_plan.this["x"].rule).recovery_point_tags["Application"] == "shop" && one(aws_backup_plan.this["x"].rule).recovery_point_tags["own5"] == "v"
    error_message = "AWS takes 10 tags for a backup, so tags of the module must not be on it."
  }
}

run "bucket_with_the_right" {
  command = plan

  variables {
    include_s3    = true
    plans         = { x = { resources = { arns = ["arn:aws:s3:::shop-dev-uploads"] } } }
    restore_tests = { files = { resource_type = "S3" } }
  }

  assert {
    condition     = contains(local.role_policies, "arn:aws:iam::aws:policy/AWSBackupServiceRolePolicyForS3Backup") && contains(local.role_policies, "arn:aws:iam::aws:policy/AWSBackupServiceRolePolicyForS3Restore")
    error_message = "The role needs the rights on buckets."
  }
}

run "buckets_can_go_back_to_any_second" {
  command = plan

  variables {
    include_s3 = true

    plans = {
      one  = { resources = { tags = { a = "b" } } }
      many = { schedules = { hourly = { every = "hour", keep_days = 3 }, daily = { keep_days = 14 }, second = { at = "15:00", keep_days = 14 }, monthly = { every = "month", keep_days = 365, cold_after_days = 30 } }, resources = { tags = { a = "c" } } }
      own  = { schedules = { daily = {}, short = { at = "15:00", keep_days = 7, continuous = true } }, resources = { tags = { a = "d" } } }
      off  = { schedules = { daily = { continuous = false } }, resources = { tags = { a = "e" } } }
      long = { schedules = { yearly = { every = "year", keep_days = 400 } }, resources = { tags = { a = "f" } } }
    }
  }

  assert {
    condition     = { for key, plan in aws_backup_plan.this : key => join(",", sort([for rule in plan.rule : rule.rule_name if rule.enable_continuous_backup])) } == { one = "daily", many = "daily", own = "short", off = "", long = "" }
    error_message = "With include_s3 each plan has one continuous schedule: yours, or the one that keeps longest and can do it. false turns it off."
  }
}

run "restore_tests_take_continuous_backups" {
  command = plan

  variables {
    include_s3    = true
    restore_tests = { files = { resource_type = "S3" }, old = { resource_type = "S3", continuous = false } }
  }

  assert {
    condition     = { for key, plan in aws_backup_restore_testing_plan.this : key => join(",", sort(plan.recovery_point_selection[0].recovery_point_types)) } == { files = "CONTINUOUS,SNAPSHOT", old = "SNAPSHOT" }
    error_message = "A test must find the continuous backup of a bucket."
  }
}

run "air_gapped_is_never_continuous_by_itself" {
  command = plan

  variables {
    include_s3       = true
    air_gapped_vault = {}
    plans            = { x = { schedules = { daily = { air_gapped = true }, weekly = { every = "week", at = "15:00", keep_days = 14 } }, resources = { tags = { a = "b" } } } }
  }

  assert {
    condition     = [for rule in aws_backup_plan.this["x"].rule : rule.rule_name if rule.enable_continuous_backup] == ["weekly"]
    error_message = "AWS cannot copy a continuous backup of Aurora into the air-gapped vault."
  }
}

run "bucket_with_own_policy" {
  command = plan

  variables {
    managed_policy_arns = ["arn:aws:iam::111122223333:policy/one-bucket"]
    plans               = { x = { resources = { arns = ["arn:aws:s3:::shop-dev-uploads"] } } }
    restore_tests       = { files = { resource_type = "S3" } }
  }

  assert {
    condition     = contains(local.role_policies, "arn:aws:iam::111122223333:policy/one-bucket") && length(aws_backup_selection.this) == 1
    error_message = "Your own policy may give the rights on buckets."
  }
}

run "disabled_key_fails" {
  command = plan

  override_data {
    target = data.aws_kms_key.this[0]
    values = { arn = "arn:aws:kms:eu-west-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e", key_state = "PendingDeletion", enabled = false, key_usage = "ENCRYPT_DECRYPT", key_spec = "SYMMETRIC_DEFAULT", customer_master_key_spec = "SYMMETRIC_DEFAULT", key_manager = "CUSTOMER" }
  }

  expect_failures = [data.aws_kms_key.this]
}

run "application_fails" {
  command = plan

  variables {
    application = "a b"
  }

  expect_failures = [var.application]
}

run "environment_fails" {
  command = plan

  variables {
    environment = "production"
  }

  expect_failures = [var.environment]
}

run "name_characters_fails" {
  command = plan

  variables {
    name = "a b"
  }

  expect_failures = [var.name]
}

run "name_length_fails" {
  command = plan

  variables {
    name = join("", [for index in range(200) : "a"])
  }

  expect_failures = [var.name]
}

run "tags_count_fails" {
  command = plan

  variables {
    tags = { for index in range(47) : "k${index}" => "v" }
  }

  expect_failures = [var.tags]
}

run "tags_aws_fails" {
  command = plan

  variables {
    tags = { "aws:x" = "v" }
  }

  expect_failures = [var.tags]
}

run "encryption_fails" {
  command = plan

  variables {
    encryption = "none"
  }

  expect_failures = [var.encryption]
}

run "kms_key_arn_fails" {
  command = plan

  variables {
    kms_key_arn = "alias/x"
  }

  expect_failures = [var.kms_key_arn]
}

run "kms_key_missing_fails" {
  command = plan

  variables {
    kms_key_arn = null
  }

  expect_failures = [var.kms_key_arn]
}

run "existing_vault_fails" {
  command = plan

  variables {
    existing_vault = { arn = "shared" }
  }

  expect_failures = [var.existing_vault]
}

run "existing_vault_lock_fails" {
  command = plan

  variables {
    existing_vault = { arn = "arn:aws:backup:eu-west-1:111122223333:backup-vault:shared" }
    lock           = {}
  }

  expect_failures = [var.existing_vault]
}

run "plan_name_fails" {
  command = plan

  variables {
    plans = { X = { schedules = { d = {} }, resources = { tags = { a = "b" } } } }
  }

  expect_failures = [var.plans]
}

run "plan_nothing_fails" {
  command = plan

  variables {
    plans = { x = { schedules = { d = {} }, resources = {} } }
  }

  expect_failures = [var.plans]
}

run "plan_arn_fails" {
  command = plan

  variables {
    plans = { x = { schedules = { d = {} }, resources = { arns = ["*"] } } }
  }

  expect_failures = [var.plans]
}

run "schedule_every_fails" {
  command = plan

  variables {
    plans = { x = { schedules = { d = { every = "minute" } }, resources = { tags = { a = "b" } } } }
  }

  expect_failures = [var.plans]
}

run "schedule_cron_fails" {
  command = plan

  variables {
    plans = { x = { schedules = { d = { cron = "0 5 * * *" } }, resources = { tags = { a = "b" } } } }
  }

  expect_failures = [var.plans]
}

run "schedule_rate_fails" {
  command = plan

  variables {
    plans = { x = { schedules = { d = { cron = "rate(1 day)" } }, resources = { tags = { a = "b" } } } }
  }

  expect_failures = [var.plans]
}

run "schedule_tags_fails" {
  command = plan

  variables {
    plans = { x = { schedules = { d = { tags = { for index in range(7) : "own${index}" => "v" } } }, resources = { tags = { a = "b" } } } }
  }

  expect_failures = [var.plans]
}

run "bucket_without_the_right_fails" {
  command = plan

  variables {
    plans = { x = { resources = { arns = ["arn:aws:s3:::shop-dev-uploads"] } } }
  }

  expect_failures = [var.plans]
}

run "schedule_keep_fails" {
  command = plan

  variables {
    plans = { x = { schedules = { d = { keep_days = 100, cold_after_days = 30 } }, resources = { tags = { a = "b" } } } }
  }

  expect_failures = [var.plans]
}

run "schedule_continuous_fails" {
  command = plan

  variables {
    plans = { x = { schedules = { d = { continuous = true, keep_days = 60 } }, resources = { tags = { a = "b" } } } }
  }

  expect_failures = [var.plans]
}

run "schedule_air_gapped_fails" {
  command = plan

  variables {
    plans = { x = { schedules = { d = { air_gapped = true } }, resources = { tags = { a = "b" } } } }
  }

  expect_failures = [var.plans]
}

run "schedule_windows_fails" {
  command = plan

  variables {
    plans = { x = { schedules = { d = { start_within_minutes = 30 } }, resources = { tags = { a = "b" } } } }
  }

  expect_failures = [var.plans]
}

run "schedule_copy_fails" {
  command = plan

  variables {
    plans = { x = { schedules = { d = { copy_to = { a = { vault_arn = "x" } } } }, resources = { tags = { a = "b" } } } }
  }

  expect_failures = [var.plans]
}

run "schedule_lock_fails" {
  command = plan

  variables {
    plans = { x = { schedules = { d = { keep_days = 5 } }, resources = { tags = { a = "b" } } } }
    lock  = { min_days = 7 }
  }

  expect_failures = [var.plans]
}

run "timezone_fails" {
  command = plan

  variables {
    timezone = "UTC+1"
  }

  expect_failures = [var.timezone]
}

run "lock_mode_fails" {
  command = plan

  variables {
    lock = { mode = "hard" }
  }

  expect_failures = [var.lock]
}

run "lock_forever_fails" {
  command = plan

  variables {
    lock = { mode = "compliance" }
  }

  expect_failures = [var.lock]
}

run "lock_days_fails" {
  command = plan

  variables {
    lock = { min_days = 9, max_days = 8 }
  }

  expect_failures = [var.lock]
}

run "may_delete_fails" {
  command = plan

  variables {
    may_delete = ["me"]
  }

  expect_failures = [var.may_delete]
}

run "accept_copies_from_fails" {
  command = plan

  variables {
    accept_copies_from = { a = {} }
  }

  expect_failures = [var.accept_copies_from]
}

run "air_gapped_vault_fails" {
  command = plan

  variables {
    air_gapped_vault = { min_days = 1 }
  }

  expect_failures = [var.air_gapped_vault]
}

run "restore_type_fails" {
  command = plan

  variables {
    restore_tests = { a = { resource_type = "Lambda" } }
  }

  expect_failures = [var.restore_tests]
}

run "restore_bucket_without_the_right_fails" {
  command = plan

  variables {
    restore_tests = { a = { resource_type = "S3" } }
  }

  expect_failures = [var.restore_tests]
}

run "restore_time_fails" {
  command = plan

  variables {
    restore_tests = { a = { resource_type = "EBS", every = "year" } }
  }

  expect_failures = [var.restore_tests]
}

run "reports_fails" {
  command = plan

  variables {
    reports = { bucket_name = "b-1", formats = ["PDF"] }
  }

  expect_failures = [var.reports]
}

run "reports_compliance_fails" {
  command = plan

  variables {
    reports = { bucket_name = "b-1", about = ["compliance"] }
  }

  expect_failures = [var.reports]
}

run "audit_fails" {
  command = plan

  variables {
    audit = { last_backup_hours = 0 }
  }

  expect_failures = [var.audit]
}

run "role_fails" {
  command = plan

  variables {
    role = { arn = "x" }
  }

  expect_failures = [var.role]
}

run "role_and_boundary_fails" {
  command = plan

  variables {
    role       = { arn = "arn:aws:iam::111122223333:role/a" }
    include_s3 = true
  }

  expect_failures = [var.role]
}

run "managed_policy_arns_fails" {
  command = plan

  variables {
    managed_policy_arns = ["x"]
  }

  expect_failures = [var.managed_policy_arns]
}

run "permissions_boundary_arn_fails" {
  command = plan

  variables {
    permissions_boundary_arn = "x"
  }

  expect_failures = [var.permissions_boundary_arn]
}

run "malware_scan_fails" {
  command = plan

  variables {
    malware_scan = { scanner_role_arn = "x" }
  }

  expect_failures = [var.malware_scan]
}

run "force_delete_fails" {
  command = plan

  variables {
    force_delete = true
    lock         = {}
  }

  expect_failures = [var.force_delete]
}

run "alarms_topic_fails" {
  command = plan

  variables {
    alarms = { sns_topic_arn = "x" }
  }

  expect_failures = [var.alarms]
}

run "alarms_key_fails" {
  command = plan

  variables {
    alarms = { disabled = ["x"] }
  }

  expect_failures = [var.alarms]
}

run "alarms_threshold_fails" {
  command = plan

  variables {
    alarms = { thresholds = { failed_backups = 0 } }
  }

  expect_failures = [var.alarms]
}

run "alerts_key_fails" {
  command = plan

  variables {
    alerts = { X = { sns_topic_arn = "arn:aws:sns:eu-west-1:111122223333:alerts" } }
  }

  expect_failures = [var.alerts]
}

run "alerts_topic_fails" {
  command = plan

  variables {
    alerts = { a = { sns_topic_arn = "x" } }
  }

  expect_failures = [var.alerts]
}

run "alerts_event_fails" {
  command = plan

  variables {
    alerts = { a = { sns_topic_arn = "arn:aws:sns:eu-west-1:111122223333:alerts", events = ["x"] } }
  }

  expect_failures = [var.alerts]
}

run "alert_with_one_event" {
  command   = apply
  state_key = "alert_with_one_event"

  variables {
    alerts = { one = { sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:alerts", events = ["copy_failed"] } }
  }

  assert {
    condition     = !can(jsondecode(aws_cloudwatch_event_rule.alert["one"].event_pattern)["$or"]) && jsondecode(aws_cloudwatch_event_rule.alert["one"].event_pattern).source[0] == "aws.backup" && jsondecode(aws_cloudwatch_event_rule.alert["one"].event_pattern)["detail-type"][0] == "Copy Job State Change"
    error_message = "EventBridge ignores $or with one entry, so one event stands alone."
  }
}

run "air_gapped_days_fail" {
  command = plan

  variables {
    air_gapped_vault = { min_days = 7, max_days = 35 }
    plans = {
      long  = { schedules = { daily = { air_gapped = true, keep_days = 365 } }, resources = { tags = { Backup = "yes" } } }
      short = { schedules = { daily = { air_gapped = true, keep_days = 3 } }, resources = { tags = { Backup = "yes" } } }
      fine  = { schedules = { daily = { air_gapped = true, keep_days = 35 } }, resources = { tags = { Backup = "yes" } } }
    }
  }

  expect_failures = [var.plans]
}

run "tags_with_a_star" {
  command   = apply
  state_key = "choose"

  variables {
    plans = {
      main = {
        resources = {
          tags             = { Backup = "yes" }
          tags_like        = { Level = "prod*" }
          arns             = ["arn:aws:dynamodb:eu-west-1:111122223333:table/orders"]
          except_tags      = { Environment = "dev" }
          except_tags_like = { Owner = "test-*" }
        }
      }
      like-only = { resources = { tags_like = { Backup = "*daily*" } } }
    }
  }

  assert {
    condition     = jsonencode(keys(aws_backup_selection.this)) == jsonencode(["like-only-tags", "main-arns", "main-tags"]) && jsonencode(tolist(aws_backup_selection.this["like-only-tags"].resources)) == jsonencode(["*"]) && one(one(aws_backup_selection.this["like-only-tags"].condition).string_like).value == "*daily*" && length(one(aws_backup_selection.this["like-only-tags"].condition).string_equals) == 0
    error_message = "A value with * is enough to choose."
  }

  assert {
    condition     = one(one(aws_backup_selection.this["main-tags"].condition).string_equals).key == "aws:ResourceTag/Backup" && one(one(aws_backup_selection.this["main-tags"].condition).string_like).key == "aws:ResourceTag/Level" && one(one(aws_backup_selection.this["main-tags"].condition).string_not_equals).value == "dev" && one(one(aws_backup_selection.this["main-tags"].condition).string_not_like).value == "test-*"
    error_message = "Each kind of tag must reach the selection."
  }

  assert {
    condition     = length(one(aws_backup_selection.this["main-arns"].condition).string_equals) + length(one(aws_backup_selection.this["main-arns"].condition).string_like) == 0 && one(one(aws_backup_selection.this["main-arns"].condition).string_not_equals).key == "aws:ResourceTag/Environment" && one(one(aws_backup_selection.this["main-arns"].condition).string_not_like).key == "aws:ResourceTag/Owner"
    error_message = "ARNs need no tag, but the exceptions count for them too."
  }
}

run "tags_without_a_star" {
  command   = apply
  state_key = "choose"

  variables {
    plans = { main = { resources = { tags = { Backup = "yes" }, arns = ["arn:aws:dynamodb:eu-west-1:111122223333:table/orders"] } } }
  }

  assert {
    condition     = length(aws_backup_selection.this["main-arns"].condition) == 0 && length(one(aws_backup_selection.this["main-tags"].condition).string_like) + length(one(aws_backup_selection.this["main-tags"].condition).string_not_equals) + length(one(aws_backup_selection.this["main-tags"].condition).string_not_like) == 0
    error_message = "Without the fields nothing is sent."
  }
}

run "restore_tests_by_tag" {
  command   = apply
  state_key = "restore_by_tag"

  variables {
    restore_tests = { orders = { resource_type = "DynamoDB", tags = { Critical = "yes" }, except_tags = { Environment = "dev" } }, all = { resource_type = "EFS" } }
  }

  assert {
    condition     = one(aws_backup_restore_testing_selection.this["orders"].protected_resource_conditions[0].string_equals).key == "aws:ResourceTag/Critical" && one(aws_backup_restore_testing_selection.this["orders"].protected_resource_conditions[0].string_not_equals).value == "dev"
    error_message = "The tags must choose what is tested."
  }

  assert {
    condition     = length(aws_backup_restore_testing_selection.this["all"].protected_resource_conditions) == 0 && jsonencode(tolist(aws_backup_restore_testing_selection.this["all"].protected_resource_arns)) == jsonencode(["*"])
    error_message = "Without tags there is no condition."
  }
}

run "air_gapped_vault_with_a_key" {
  command   = apply
  state_key = "air_gapped_key"

  variables {
    air_gapped_vault = { kms_key = { arn = "arn:aws:kms:eu-west-1:444455556666:key/22222222-2222-4222-8222-222222222222" } }
    plans            = { main = { schedules = { daily = { air_gapped = true } }, resources = { tags = { Backup = "yes" } } } }
  }

  assert {
    condition     = aws_backup_logically_air_gapped_vault.this[0].encryption_key_arn == "arn:aws:kms:eu-west-1:444455556666:key/22222222-2222-4222-8222-222222222222"
    error_message = "The vault must get the key."
  }

  assert {
    condition     = local.role_statements["use-air-gapped-key"].statements["UseAirGappedKey"].resources == ["arn:aws:kms:eu-west-1:444455556666:key/22222222-2222-4222-8222-222222222222"] && local.role_statements["use-air-gapped-key"].statements["GrantAirGappedKey"].actions == ["kms:CreateGrant"] && length(local.role_statements["use-air-gapped-key"].statements["GrantAirGappedKey"].conditions) == 2 && contains(keys(local.role_statements), "use-key")
    error_message = "The role may use this key, and only through AWS Backup."
  }
}

run "air_gapped_vault_with_the_key_of_aws" {
  command = plan

  variables {
    encryption       = "aws_key"
    kms_key_arn      = null
    air_gapped_vault = { kms_key = null }
  }

  assert {
    condition     = length(local.role_statements) == 0
    error_message = "Without keys the role has no right on a key."
  }
}

run "audit_by_tag" {
  command   = apply
  state_key = "audit_scope"

  variables {
    audit = { only_tags = { Critical = "yes" }, locked = true, other_region = true, other_account = true }
  }

  assert {
    condition     = toset([for control in aws_backup_framework.this[0].control : control.name if length(control.scope) > 0]) == toset(["BACKUP_LAST_RECOVERY_POINT_CREATED", "BACKUP_RESOURCES_PROTECTED_BY_BACKUP_PLAN", "BACKUP_RESOURCES_PROTECTED_BY_BACKUP_VAULT_LOCK", "BACKUP_RESOURCES_PROTECTED_BY_CROSS_REGION", "BACKUP_RESOURCES_PROTECTED_BY_CROSS_ACCOUNT"]) && alltrue([for control in aws_backup_framework.this[0].control : control.scope[0].tags == tomap({ Critical = "yes" }) if length(control.scope) > 0])
    error_message = "The tag limits the checks of resources, and not those of backups and vaults."
  }
}

run "audit_by_type" {
  command   = apply
  state_key = "audit_scope"

  variables {
    audit = { only_types = ["RDS", "S3"] }
  }

  assert {
    condition     = one([for control in aws_backup_framework.this[0].control : join(",", sort(control.scope[0].compliance_resource_types)) if control.name == "BACKUP_RESOURCES_PROTECTED_BY_BACKUP_PLAN"]) == "RDS,S3"
    error_message = "The types limit the checks."
  }
}

run "audit_of_everything" {
  command   = apply
  state_key = "audit_scope"

  variables {
    audit = {}
  }

  assert {
    condition     = alltrue([for control in aws_backup_framework.this[0].control : length(control.scope) == 0])
    error_message = "By default the checks look at everything."
  }
}

run "reports_of_the_organization" {
  command   = apply
  state_key = "reports_scope"

  variables {
    audit   = {}
    reports = { bucket_name = "shop-dev-reports", about = ["backups", "compliance"], accounts = ["ROOT"], organization_units = ["ou-ab12-c3d4e5f6"], regions = ["*"] }
  }

  assert {
    condition     = one(aws_backup_report_plan.this["backups"].report_setting[0].accounts) == "ROOT" && one(aws_backup_report_plan.this["backups"].report_setting[0].organization_units) == "ou-ab12-c3d4e5f6" && one(aws_backup_report_plan.this["backups"].report_setting[0].regions) == "*"
    error_message = "The report must cover the organization."
  }

  assert {
    condition     = aws_backup_report_plan.this["compliance"].report_setting[0].accounts == null && aws_backup_report_plan.this["compliance"].report_setting[0].organization_units == null && aws_backup_report_plan.this["compliance"].report_setting[0].regions == null
    error_message = "AWS has the report about compliance only for one account."
  }
}

run "reports_of_this_account" {
  command   = apply
  state_key = "reports_scope"

  variables {
    reports = { bucket_name = "shop-dev-reports", about = ["backups"] }
  }

  assert {
    condition     = aws_backup_report_plan.this["backups"].report_setting[0].accounts == null && aws_backup_report_plan.this["backups"].report_setting[0].organization_units == null && aws_backup_report_plan.this["backups"].report_setting[0].regions == null
    error_message = "Without the fields nothing is sent."
  }
}

run "tags_like_without_star_fails" {
  command = plan

  variables {
    plans = { a = { resources = { tags_like = { Backup = "daily" } } } }
  }

  expect_failures = [var.plans]
}

run "except_tags_like_without_star_fails" {
  command = plan

  variables {
    plans = { a = { resources = { tags = { Backup = "daily" }, except_tags_like = { Owner = "test" } } } }
  }

  expect_failures = [var.plans]
}

run "except_tags_alone_fails" {
  command = plan

  variables {
    plans = { a = { resources = { except_tags = { Owner = "test" } } } }
  }

  expect_failures = [var.plans]
}

run "air_gapped_key_fails" {
  command = plan

  variables {
    air_gapped_vault = { kms_key = { arn = "alias/backup" } }
  }

  expect_failures = [var.air_gapped_vault]
}

run "restore_tags_with_arns_fails" {
  command = plan

  variables {
    restore_tests = { a = { resource_type = "EBS", arns = ["arn:aws:ec2:eu-west-1:111122223333:volume/vol-0123456789abcdef0"], tags = { Critical = "yes" } } }
  }

  expect_failures = [var.restore_tests]
}

run "restore_too_many_arns_fails" {
  command = plan

  variables {
    restore_tests = { a = { resource_type = "EBS", arns = [for number in range(31) : "arn:aws:ec2:eu-west-1:111122223333:volume/vol-${number}"] } }
  }

  expect_failures = [var.restore_tests]
}

run "reports_account_fails" {
  command = plan

  variables {
    reports = { bucket_name = "b-1", accounts = ["root"] }
  }

  expect_failures = [var.reports]
}

run "reports_unit_fails" {
  command = plan

  variables {
    reports = { bucket_name = "b-1", organization_units = ["dev"] }
  }

  expect_failures = [var.reports]
}

run "reports_region_fails" {
  command = plan

  variables {
    reports = { bucket_name = "b-1", regions = ["Ireland"] }
  }

  expect_failures = [var.reports]
}

run "reports_json_of_regions_fails" {
  command = plan

  variables {
    reports = { bucket_name = "b-1", formats = ["JSON"], regions = ["*"] }
  }

  expect_failures = [var.reports]
}

run "audit_two_tags_fails" {
  command = plan

  variables {
    audit = { only_tags = { a = "b", c = "d" } }
  }

  expect_failures = [var.audit]
}

run "audit_tag_without_value_fails" {
  command = plan

  variables {
    audit = { only_tags = { a = "" } }
  }

  expect_failures = [var.audit]
}

run "audit_tags_and_types_fails" {
  command = plan

  variables {
    audit = { only_tags = { a = "b" }, only_types = ["RDS"] }
  }

  expect_failures = [var.audit]
}

run "audit_type_fails" {
  command = plan

  variables {
    audit = { only_types = ["AWS::RDS::DBInstance"] }
  }

  expect_failures = [var.audit]
}

run "legal_holds_on" {
  command   = apply
  state_key = "holds"

  variables {
    tags = { Team = "legal" }

    legal_holds = {
      all    = { description = "Ticket LEGAL-1" }
      orders = { title = "Case 17", description = "Ticket LEGAL-17", resource_arns = ["arn:aws:dynamodb:eu-west-1:111122223333:table/orders", "arn:aws:dynamodb:eu-west-1:111122223333:table/customers"], made_between = { from = "2024-02-29", to = "2024-02-29" } }
      vaults = { description = "Ticket LEGAL-2", vault_names = ["other", "air"] }
    }
  }

  assert {
    condition = jsondecode(aws_cloudcontrolapi_resource.legal_hold["all"].desired_state) == {
      Title                  = "shop-dev-main-all"
      Description            = "Ticket LEGAL-1"
      RecoveryPointSelection = { VaultNames = ["shop-dev-main"] }
      Tags                   = [{ Key = "Application", Value = "shop" }, { Key = "Environment", Value = "dev" }, { Key = "ManagedBy", Value = "Terraform" }, { Key = "Name", Value = "shop-dev-main-all" }, { Key = "Team", Value = "legal" }]
    }
    error_message = "Without a choice a hold takes all backups of the vault."
  }

  assert {
    condition     = jsondecode(aws_cloudcontrolapi_resource.legal_hold["orders"].desired_state).Title == "Case 17" && jsondecode(aws_cloudcontrolapi_resource.legal_hold["orders"].desired_state).RecoveryPointSelection == { ResourceIdentifiers = ["arn:aws:dynamodb:eu-west-1:111122223333:table/customers", "arn:aws:dynamodb:eu-west-1:111122223333:table/orders"], DateRange = { FromDate = "2024-02-29T00:00:00Z", ToDate = "2024-02-29T23:59:59Z" } }
    error_message = "With resource_arns no vault is sent, and both days are included."
  }

  assert {
    condition     = jsondecode(aws_cloudcontrolapi_resource.legal_hold["vaults"].desired_state).RecoveryPointSelection == { VaultNames = ["air", "other"] } && alltrue([for hold in aws_cloudcontrolapi_resource.legal_hold : hold.type_name == "AWS::Backup::LegalHold"])
    error_message = "vault_names must replace the vault of the module."
  }
}

run "legal_holds_off_again" {
  command   = apply
  state_key = "holds"

  assert {
    condition     = length(aws_cloudcontrolapi_resource.legal_hold) == 0 && length(aws_backup_vault.this) == 1
    error_message = "The holds go and the vault stays."
  }
}

run "legal_hold_of_a_vault_that_exists" {
  command   = apply
  state_key = "existing"

  variables {
    existing_vault = { arn = "arn:aws:backup:eu-west-1:111122223333:backup-vault:shared" }
    legal_holds    = { all = { description = "Ticket LEGAL-1", title = null, made_between = null } }
  }

  assert {
    condition     = jsondecode(aws_cloudcontrolapi_resource.legal_hold["all"].desired_state).RecoveryPointSelection == { VaultNames = ["shared"] }
    error_message = "The hold must take the vault of existing_vault."
  }
}

run "legal_hold_released_by_hand_fails" {
  command   = apply
  state_key = "released"

  variables {
    legal_holds = { all = { description = "Ticket LEGAL-1" } }
  }

  override_resource {
    target = aws_cloudcontrolapi_resource.legal_hold
    values = { properties = "{\"Status\":\"CANCELED\"}" }
  }

  expect_failures = [aws_cloudcontrolapi_resource.legal_hold]
}

run "legal_holds_label_fails" {
  command = plan

  variables {
    legal_holds = { Case_17 = { description = "x" } }
  }

  expect_failures = [var.legal_holds]
}

run "legal_holds_empty_description_fails" {
  command = plan

  variables {
    legal_holds = { a = { description = "" } }
  }

  expect_failures = [var.legal_holds]
}

run "legal_holds_long_description_fails" {
  command = plan

  variables {
    legal_holds = { a = { description = join("", [for index in range(281) : "a"]) } }
  }

  expect_failures = [var.legal_holds]
}

run "legal_holds_empty_title_fails" {
  command = plan

  variables {
    legal_holds = { a = { description = "x", title = " " } }
  }

  expect_failures = [var.legal_holds]
}

run "legal_holds_vaults_and_resources_fails" {
  command = plan

  variables {
    legal_holds = { a = { description = "x", vault_names = ["main"], resource_arns = ["arn:aws:dynamodb:eu-west-1:111122223333:table/orders"] } }
  }

  expect_failures = [var.legal_holds]
}

run "legal_holds_vault_arn_fails" {
  command = plan

  variables {
    legal_holds = { a = { description = "x", vault_names = ["arn:aws:backup:eu-west-1:111122223333:backup-vault:main"] } }
  }

  expect_failures = [var.legal_holds]
}

run "legal_holds_resource_pattern_fails" {
  command = plan

  variables {
    legal_holds = { a = { description = "x", resource_arns = ["arn:aws:dynamodb:eu-west-1:111122223333:table/*"] } }
  }

  expect_failures = [var.legal_holds]
}

run "legal_holds_wrong_day_fails" {
  command = plan

  variables {
    legal_holds = { a = { description = "x", made_between = { from = "2026-02-30", to = "2026-03-01" } } }
  }

  expect_failures = [var.legal_holds]
}

run "legal_holds_wrong_order_fails" {
  command = plan

  variables {
    legal_holds = { a = { description = "x", made_between = { from = "2026-03-02", to = "2026-03-01" } } }
  }

  expect_failures = [var.legal_holds]
}

run "legal_holds_future_fails" {
  command = plan

  variables {
    legal_holds = { a = { description = "x", made_between = { from = "2026-03-02", to = "2999-03-01" } } }
  }

  expect_failures = [var.legal_holds]
}

run "legal_holds_count_fails" {
  command = plan

  variables {
    legal_holds = { for index in range(51) : "h${index}" => { description = "x" } }
  }

  expect_failures = [var.legal_holds]
}
