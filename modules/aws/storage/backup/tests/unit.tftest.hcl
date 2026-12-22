# Unit tests: mock provider only, no AWS calls. The children (security/iam/role and
# observability/cloudwatch/alarm) run against the same mock provider. Mismatch tests use the
# placeholder "caller-account" for the caller instead of a second account ID.

mock_provider "aws" {
  mock_data "aws_caller_identity" {
    defaults = {
      account_id = "111122223333"
    }
  }

  mock_data "aws_partition" {
    defaults = {
      partition = "aws"
    }
  }

  mock_data "aws_region" {
    defaults = {
      region = "us-east-1"
    }
  }

  mock_data "aws_kms_key" {
    defaults = {
      arn            = "arn:aws:kms:us-east-1:111122223333:key/1234abcd-12ab-34cd-86ef-1234567890ab"
      key_state      = "Enabled"
      enabled        = true
      key_manager    = "CUSTOMER"
      key_spec       = "SYMMETRIC_DEFAULT"
      key_usage      = "ENCRYPT_DECRYPT"
      aws_account_id = "111122223333"
    }
  }

  mock_data "aws_backup_vault" {
    defaults = {
      arn         = "arn:aws:backup:us-east-1:111122223333:backup-vault:shared-vault"
      kms_key_arn = "arn:aws:kms:us-east-1:111122223333:key/1234abcd-12ab-34cd-86ef-1234567890ab"
    }
  }

  mock_resource "aws_backup_vault" {
    defaults = {
      arn = "arn:aws:backup:us-east-1:111122223333:backup-vault:orders-dev-backup"
    }
  }

  mock_resource "aws_backup_plan" {
    defaults = {
      arn = "arn:aws:backup:us-east-1:111122223333:backup-plan:11111111-2222-3333-4444-555555555555"
      id  = "11111111-2222-3333-4444-555555555555"
    }
  }

  mock_resource "aws_backup_restore_testing_plan" {
    defaults = {
      arn = "arn:aws:backup:us-east-1:111122223333:restore-testing-plan:orders_dev_backup_restore-abcdef"
    }
  }

  mock_resource "aws_iam_role" {
    defaults = {
      arn = "arn:aws:iam::111122223333:role/orders-dev-backup-backup"
    }
  }

  mock_resource "aws_cloudwatch_metric_alarm" {
    defaults = {
      arn = "arn:aws:cloudwatch:us-east-1:111122223333:alarm:orders-dev-backup"
    }
  }
}

variables {
  application = "orders"
  environment = "dev"
  name        = "backup"
  kms_key_arn = "arn:aws:kms:us-east-1:111122223333:key/1234abcd-12ab-34cd-86ef-1234567890ab"
}

# ---------------------------------------------------------------------------------------------
# Defaults and names
# ---------------------------------------------------------------------------------------------

run "defaults" {
  command = plan

  assert {
    condition     = aws_backup_vault.this["this"].name == "orders-dev-backup"
    error_message = "The vault must be named <application>-<environment>-<name>."
  }

  assert {
    condition     = aws_backup_vault.this["this"].kms_key_arn == var.kms_key_arn
    error_message = "The vault must be encrypted with kms_key_arn."
  }

  assert {
    condition     = aws_backup_vault.this["this"].force_destroy == false
    error_message = "force_destroy must default to false."
  }

  assert {
    condition     = aws_backup_vault.this["this"].tags == tomap({ Application = "orders", Environment = "dev", Name = "orders-dev-backup", ManagedBy = "Terraform" })
    error_message = "The vault must carry exactly the four governance tags by default."
  }

  assert {
    condition     = aws_backup_plan.this["this"].name == "orders-dev-backup" && length(aws_backup_plan.this["this"].rule) == 1
    error_message = "The default plan must exist with one rule."
  }

  assert {
    condition = alltrue([
      for rule in aws_backup_plan.this["this"].rule :
      rule.rule_name == "daily" && rule.schedule == "cron(0 5 ? * * *)" && rule.schedule_expression_timezone == "Etc/UTC" &&
      rule.start_window == 480 && rule.completion_window == 10080 && rule.enable_continuous_backup == false &&
      rule.lifecycle[0].delete_after == 35 && rule.lifecycle[0].cold_storage_after == null &&
      rule.target_vault_name == "orders-dev-backup" && length(rule.copy_action) == 0
    ])
    error_message = "The default rule must be daily at cron(0 5 ? * * *) UTC, windows 480/10080, delete_after 35, no copies."
  }

  assert {
    condition     = alltrue([for rule in aws_backup_plan.this["this"].rule : rule.recovery_point_tags == tomap(local.governance_tags)])
    error_message = "Recovery points must carry the governance tags by default."
  }

  assert {
    condition     = length(aws_backup_vault_lock_configuration.this) == 0 && length(aws_backup_vault_notifications.this) == 0
    error_message = "Vault lock and notifications must be off by default."
  }

  assert {
    condition     = length(aws_backup_restore_testing_plan.this) == 0 && length(aws_backup_restore_testing_selection.this) == 0
    error_message = "Restore testing must be off by default."
  }

  assert {
    condition     = length(aws_backup_selection.this) == 0
    error_message = "No selection by default."
  }

  assert {
    condition     = length(module.role) == 1 && local.create_role
    error_message = "The service role must be created by default."
  }

  assert {
    condition     = length(local.alarms) == 0
    error_message = "Alarms must be off by default."
  }

  assert {
    condition     = length(data.aws_backup_vault.existing) == 0
    error_message = "No existing vault is read by default."
  }

  assert {
    condition     = keys(aws_backup_vault.this) == ["this"] && keys(aws_backup_plan.this) == ["this"] && toset(keys(module.role)) == toset(["this"])
    error_message = "Optional single objects must use for_each with the fixed key \"this\" (standard 05)."
  }
}

run "defaults_outputs" {
  command = apply

  assert {
    condition     = output.kms_key_arn == var.kms_key_arn
    error_message = "kms_key_arn output must echo the caller's key ARN."
  }

  assert {
    condition     = output.restore_testing_plan_arn == null
    error_message = "restore_testing_plan_arn must be null when restore testing is off."
  }

  assert {
    condition     = output.alarm_arns == {}
    error_message = "alarm_arns must be empty when alarms are off."
  }

  assert {
    condition     = output.backup_plan_arn == "arn:aws:backup:us-east-1:111122223333:backup-plan:11111111-2222-3333-4444-555555555555"
    error_message = "backup_plan_arn must be the plan ARN."
  }

  assert {
    condition     = output.role_arn == "arn:aws:iam::111122223333:role/orders-dev-backup-backup"
    error_message = "role_arn must be the created role's ARN."
  }

  assert {
    condition     = output.id == "orders-dev-backup" && output.name == "orders-dev-backup"
    error_message = "id and name must be the vault name."
  }

  assert {
    condition     = output.arn == output.vault_arn && output.vault_arn == "arn:aws:backup:us-east-1:111122223333:backup-vault:orders-dev-backup"
    error_message = "arn and vault_arn must be the vault ARN."
  }
}

run "role_call_defaults" {
  command = plan

  assert {
    condition     = local.role_managed_policy_arns == { backup = "arn:aws:iam::aws:policy/service-role/AWSBackupServiceRolePolicyForBackup" }
    error_message = "By default the role carries only AWSBackupServiceRolePolicyForBackup."
  }

  assert {
    condition = jsondecode(local.role_kms_policy) == {
      Version = "2012-10-17"
      Statement = [
        {
          Sid      = "UseVaultKey"
          Effect   = "Allow"
          Action   = ["kms:Decrypt", "kms:DescribeKey", "kms:GenerateDataKey"]
          Resource = "arn:aws:kms:us-east-1:111122223333:key/1234abcd-12ab-34cd-86ef-1234567890ab"
        },
        {
          Sid      = "CreateGrantForBackup"
          Effect   = "Allow"
          Action   = "kms:CreateGrant"
          Resource = "arn:aws:kms:us-east-1:111122223333:key/1234abcd-12ab-34cd-86ef-1234567890ab"
          Condition = {
            Bool                       = { "kms:GrantIsForAWSResource" = "true" }
            StringLike                 = { "kms:ViaService" = "backup.*.amazonaws.com" }
            "ForAnyValue:StringEquals" = { "kms:EncryptionContextKeys" = "aws:backup:backup-vault" }
          }
        },
      ]
    }
    error_message = "The inline KMS policy must grant Decrypt, DescribeKey, GenerateDataKey and a conditioned CreateGrant on kms_key_arn only."
  }
}

run "role_s3_and_restore_policies" {
  command = plan

  variables {
    role = { s3 = true }
    restore_testing = {
      create   = true
      schedule = "cron(0 8 ? * SUN *)"
      selections = {
        ebs = { protected_resource_type = "EBS", protected_resource_arns = ["arn:aws:ec2:us-east-1:111122223333:volume/vol-0123456789abcdef0"] }
      }
    }
  }

  assert {
    condition = local.role_managed_policy_arns == {
      backup     = "arn:aws:iam::aws:policy/service-role/AWSBackupServiceRolePolicyForBackup"
      restores   = "arn:aws:iam::aws:policy/service-role/AWSBackupServiceRolePolicyForRestores"
      s3_backup  = "arn:aws:iam::aws:policy/AWSBackupServiceRolePolicyForS3Backup"
      s3_restore = "arn:aws:iam::aws:policy/AWSBackupServiceRolePolicyForS3Restore"
    }
    error_message = "role.s3 and restore testing must add the S3 and restore managed policies."
  }
}

run "existing_role" {
  command = plan

  variables {
    role = { create = false, arn = "arn:aws:iam::111122223333:role/backup-operator" }
    selections = {
      tagged = { resources = ["arn:aws:dynamodb:us-east-1:111122223333:table/orders"] }
    }
  }

  assert {
    condition     = length(module.role) == 0
    error_message = "No role is created when role.create = false."
  }

  assert {
    condition     = aws_backup_selection.this["tagged"].iam_role_arn == "arn:aws:iam::111122223333:role/backup-operator"
    error_message = "Selections must use role.arn."
  }
}

run "plan_off" {
  command = apply

  variables {
    plan = { create = false }
  }

  assert {
    condition     = length(aws_backup_plan.this) == 0 && length(module.role) == 0
    error_message = "plan.create = false creates no plan and no role."
  }

  assert {
    condition     = output.backup_plan_arn == null && output.role_arn == null
    error_message = "backup_plan_arn and role_arn must be null without a plan."
  }

  assert {
    condition     = length(aws_backup_vault.this) == 1
    error_message = "The vault is still created without a plan."
  }
}

run "name_50_characters_unhashed" {
  command = plan

  variables {
    name = "abcdefghijabcdefghijabcdefghijabcdefghi"
  }

  assert {
    condition     = length(local.rendered_name) == 50 && aws_backup_vault.this["this"].name == local.rendered_name && aws_backup_plan.this["this"].name == local.rendered_name
    error_message = "A 50-character rendered name must be used unchanged."
  }
}

run "name_51_characters_hashed" {
  command = plan

  variables {
    name = "abcdefghijabcdefghijabcdefghijabcdefghij"
  }

  assert {
    condition     = length(local.rendered_name) == 51 && aws_backup_vault.this["this"].name == "${substr("orders-dev-abcdefghijabcdefghijabcdefghijabcdefghij", 0, 44)}-${substr(md5("orders-dev-abcdefghijabcdefghijabcdefghijabcdefghij"), 0, 5)}"
    error_message = "A 51-character rendered name must become its first 44 characters, -, and 5 MD5 hex characters."
  }

  assert {
    condition     = length(aws_backup_vault.this["this"].name) == 50 && aws_backup_plan.this["this"].name == aws_backup_vault.this["this"].name
    error_message = "The hashed vault and plan names must be 50 characters."
  }

  assert {
    condition     = aws_backup_vault.this["this"].tags["Name"] == "orders-dev-abcdefghijabcdefghijabcdefghijabcdefghij"
    error_message = "The Name tag must carry the full rendered name."
  }
}

run "restore_plan_name" {
  command = plan

  variables {
    restore_testing = {
      create   = true
      schedule = "cron(0 8 ? * SUN *)"
      selections = {
        ebs = { protected_resource_type = "EBS", protected_resource_arns = ["arn:aws:ec2:us-east-1:111122223333:volume/vol-0123456789abcdef0"] }
      }
    }
  }

  assert {
    condition     = aws_backup_restore_testing_plan.this["this"].name == "orders_dev_backup_restore"
    error_message = "The restore testing plan name must be the rendered name with _ and the _restore suffix."
  }
}

run "restore_plan_name_hashed" {
  command = plan

  variables {
    name = "abcdefghijabcdefghijabcdefghijabcdefghij"
    restore_testing = {
      create   = true
      schedule = "cron(0 8 ? * SUN *)"
      selections = {
        ebs = { protected_resource_type = "EBS", protected_resource_arns = ["arn:aws:ec2:us-east-1:111122223333:volume/vol-0123456789abcdef0"] }
      }
    }
  }

  assert {
    condition     = aws_backup_restore_testing_plan.this["this"].name == "${substr("orders_dev_abcdefghijabcdefghijabcdefghijabcdefghij", 0, 36)}_${substr(md5("orders-dev-abcdefghijabcdefghijabcdefghijabcdefghij"), 0, 5)}_restore"
    error_message = "A long restore testing plan name must be 36 characters, _, 5 MD5 hex characters and _restore."
  }

  assert {
    condition     = length(aws_backup_restore_testing_plan.this["this"].name) == 50 && can(regex("^[A-Za-z0-9_]+$", aws_backup_restore_testing_plan.this["this"].name))
    error_message = "The hashed restore testing plan name must be 50 characters of [A-Za-z0-9_]."
  }
}

run "caller_tags_do_not_override_governance" {
  command = plan

  variables {
    tags = { Team = "payments", Name = "override" }
  }

  assert {
    condition     = aws_backup_vault.this["this"].tags["Team"] == "payments" && aws_backup_vault.this["this"].tags["Name"] == "orders-dev-backup"
    error_message = "Caller tags must merge first and governance tags win."
  }
}

# ---------------------------------------------------------------------------------------------
# Existing vault
# ---------------------------------------------------------------------------------------------

run "existing_vault" {
  command = apply

  variables {
    vault = { create = false, arn = "arn:aws:backup:us-east-1:111122223333:backup-vault:shared-vault" }
  }

  override_data {
    target = data.aws_backup_vault.existing["this"]
    values = {
      name        = "shared-vault"
      arn         = "arn:aws:backup:us-east-1:111122223333:backup-vault:shared-vault"
      kms_key_arn = "arn:aws:kms:us-east-1:111122223333:key/1234abcd-12ab-34cd-86ef-1234567890ab"
    }
  }

  assert {
    condition     = length(aws_backup_vault.this) == 0
    error_message = "No vault is created when vault.create = false."
  }

  assert {
    condition     = output.vault_arn == "arn:aws:backup:us-east-1:111122223333:backup-vault:shared-vault" && output.name == "shared-vault"
    error_message = "The outputs must name the existing vault."
  }

  assert {
    condition     = alltrue([for rule in aws_backup_plan.this["this"].rule : rule.target_vault_name == "shared-vault"])
    error_message = "The plan must target the existing vault."
  }
}

run "existing_vault_other_key" {
  command = plan

  variables {
    vault = { create = false, arn = "arn:aws:backup:us-east-1:111122223333:backup-vault:shared-vault" }
  }

  override_data {
    target = data.aws_backup_vault.existing["this"]
    values = {
      name        = "shared-vault"
      arn         = "arn:aws:backup:us-east-1:111122223333:backup-vault:shared-vault"
      kms_key_arn = "arn:aws:kms:us-east-1:111122223333:key/0000aaaa-12ab-34cd-86ef-1234567890ab"
    }
  }

  expect_failures = [data.aws_backup_vault.existing]
}

run "existing_vault_other_region" {
  command = plan

  variables {
    vault = { create = false, arn = "arn:aws:backup:eu-west-1:111122223333:backup-vault:shared-vault" }
  }

  expect_failures = [data.aws_backup_vault.existing]
}

run "existing_vault_other_account" {
  command = plan

  variables {
    vault = { create = false, arn = "arn:aws:backup:us-east-1:111122223333:backup-vault:shared-vault" }
  }

  override_data {
    target = data.aws_caller_identity.current
    values = { account_id = "caller-account" }
  }

  override_data {
    target = data.aws_kms_key.this
    values = {
      arn            = "arn:aws:kms:us-east-1:111122223333:key/1234abcd-12ab-34cd-86ef-1234567890ab"
      key_state      = "Enabled"
      enabled        = true
      key_manager    = "CUSTOMER"
      key_spec       = "SYMMETRIC_DEFAULT"
      key_usage      = "ENCRYPT_DECRYPT"
      aws_account_id = "caller-account"
    }
  }

  expect_failures = [data.aws_backup_vault.existing]
}

# ---------------------------------------------------------------------------------------------
# KMS (standard 03 section 3.3)
# ---------------------------------------------------------------------------------------------

run "kms_key_id_accepted" {
  command = plan

  variables {
    kms_key_arn = "1234abcd-12ab-34cd-86ef-1234567890ab"
  }

  assert {
    condition     = aws_backup_vault.this["this"].kms_key_arn == "arn:aws:kms:us-east-1:111122223333:key/1234abcd-12ab-34cd-86ef-1234567890ab"
    error_message = "A key ID must resolve to the key ARN on the vault."
  }
}

run "kms_alias_rejected" {
  command = plan

  variables {
    kms_key_arn = "alias/aws/backup"
  }

  expect_failures = [var.kms_key_arn]
}

run "kms_disabled_rejected" {
  command = plan

  override_data {
    target = data.aws_kms_key.this
    values = {
      arn            = "arn:aws:kms:us-east-1:111122223333:key/1234abcd-12ab-34cd-86ef-1234567890ab"
      key_state      = "Disabled"
      enabled        = false
      key_manager    = "CUSTOMER"
      key_spec       = "SYMMETRIC_DEFAULT"
      key_usage      = "ENCRYPT_DECRYPT"
      aws_account_id = "111122223333"
    }
  }

  expect_failures = [data.aws_kms_key.this]
}

run "kms_aws_managed_rejected" {
  command = plan

  override_data {
    target = data.aws_kms_key.this
    values = {
      arn            = "arn:aws:kms:us-east-1:111122223333:key/1234abcd-12ab-34cd-86ef-1234567890ab"
      key_state      = "Enabled"
      enabled        = true
      key_manager    = "AWS"
      key_spec       = "SYMMETRIC_DEFAULT"
      key_usage      = "ENCRYPT_DECRYPT"
      aws_account_id = "111122223333"
    }
  }

  expect_failures = [data.aws_kms_key.this]
}

run "kms_wrong_spec_rejected" {
  command = plan

  override_data {
    target = data.aws_kms_key.this
    values = {
      arn            = "arn:aws:kms:us-east-1:111122223333:key/1234abcd-12ab-34cd-86ef-1234567890ab"
      key_state      = "Enabled"
      enabled        = true
      key_manager    = "CUSTOMER"
      key_spec       = "RSA_2048"
      key_usage      = "ENCRYPT_DECRYPT"
      aws_account_id = "111122223333"
    }
  }

  expect_failures = [data.aws_kms_key.this]
}

run "kms_wrong_usage_rejected" {
  command = plan

  override_data {
    target = data.aws_kms_key.this
    values = {
      arn            = "arn:aws:kms:us-east-1:111122223333:key/1234abcd-12ab-34cd-86ef-1234567890ab"
      key_state      = "Enabled"
      enabled        = true
      key_manager    = "CUSTOMER"
      key_spec       = "SYMMETRIC_DEFAULT"
      key_usage      = "GENERATE_VERIFY_MAC"
      aws_account_id = "111122223333"
    }
  }

  expect_failures = [data.aws_kms_key.this]
}

run "kms_other_account_rejected" {
  command = plan

  override_data {
    target = data.aws_kms_key.this
    values = {
      arn            = "arn:aws:kms:us-east-1:111122223333:key/1234abcd-12ab-34cd-86ef-1234567890ab"
      key_state      = "Enabled"
      enabled        = true
      key_manager    = "CUSTOMER"
      key_spec       = "SYMMETRIC_DEFAULT"
      key_usage      = "ENCRYPT_DECRYPT"
      aws_account_id = "caller-account"
    }
  }

  expect_failures = [data.aws_kms_key.this]
}

# ---------------------------------------------------------------------------------------------
# V1, V2 vault
# ---------------------------------------------------------------------------------------------

run "v1_existing_without_arn" {
  command = plan

  variables {
    vault = { create = false }
  }

  expect_failures = [var.vault]
}

run "v1_create_with_arn" {
  command = plan

  variables {
    vault = { create = true, arn = "arn:aws:backup:us-east-1:111122223333:backup-vault:shared-vault" }
  }

  expect_failures = [var.vault]
}

run "v2_bad_vault_arn" {
  command = plan

  variables {
    vault = { create = false, arn = "arn:aws:backup:us-east-1:111122223333:backup-plan:shared-vault" }
  }

  expect_failures = [var.vault]
}

# ---------------------------------------------------------------------------------------------
# V3, V4 lock and ownership
# ---------------------------------------------------------------------------------------------

run "v3_lock_on_existing_vault" {
  command = plan

  variables {
    vault      = { create = false, arn = "arn:aws:backup:us-east-1:111122223333:backup-vault:shared-vault" }
    vault_lock = { create = true }
  }

  expect_failures = [var.vault_lock]
}

run "v3_notifications_on_existing_vault" {
  command = plan

  variables {
    vault         = { create = false, arn = "arn:aws:backup:us-east-1:111122223333:backup-vault:shared-vault" }
    notifications = { create = true, topic_arn = "arn:aws:sns:us-east-1:111122223333:backup-events" }
  }

  expect_failures = [var.notifications]
}

run "v4_governance_lock" {
  command = plan

  variables {
    vault_lock = { create = true, min_retention_days = 7, max_retention_days = 365 }
  }

  assert {
    condition     = aws_backup_vault_lock_configuration.this["this"].changeable_for_days == null && aws_backup_vault_lock_configuration.this["this"].min_retention_days == 7 && aws_backup_vault_lock_configuration.this["this"].max_retention_days == 365
    error_message = "A governance lock has no changeable_for_days and the given retention bounds."
  }
}

run "v4_compliance_lock" {
  command = plan

  variables {
    vault_lock = { create = true, mode = "compliance", grace_period_days = 3, acknowledge_immutability = true, min_retention_days = 7 }
  }

  assert {
    condition     = aws_backup_vault_lock_configuration.this["this"].changeable_for_days == 3
    error_message = "A compliance lock sets changeable_for_days to the grace period."
  }
}

run "v4_governance_with_grace" {
  command = plan

  variables {
    vault_lock = { create = true, grace_period_days = 3 }
  }

  expect_failures = [var.vault_lock]
}

run "v4_compliance_without_acknowledgement" {
  command = plan

  variables {
    vault_lock = { create = true, mode = "compliance", grace_period_days = 3 }
  }

  expect_failures = [var.vault_lock]
}

run "v4_compliance_short_grace" {
  command = plan

  variables {
    vault_lock = { create = true, mode = "compliance", grace_period_days = 2, acknowledge_immutability = true }
  }

  expect_failures = [var.vault_lock]
}

run "v4_bad_mode" {
  command = plan

  variables {
    vault_lock = { create = true, mode = "strict" }
  }

  expect_failures = [var.vault_lock]
}

run "v4_retention_out_of_range" {
  command = plan

  variables {
    vault_lock = { create = true, min_retention_days = 0 }
  }

  expect_failures = [var.vault_lock]
}

run "v4_min_above_max" {
  command = plan

  variables {
    vault_lock = { create = true, min_retention_days = 30, max_retention_days = 7 }
  }

  expect_failures = [var.vault_lock]
}

# ---------------------------------------------------------------------------------------------
# V5 to V9 plan rules
# ---------------------------------------------------------------------------------------------

run "v5_rule_without_delete_after" {
  command = plan

  variables {
    plan = { rules = { weekly = {} } }
  }

  expect_failures = [var.plan]
}

run "v5_cold_storage_too_short" {
  command = plan

  variables {
    plan = { rules = { monthly = { lifecycle = { delete_after = 120, cold_storage_after = 31 } } } }
  }

  expect_failures = [var.plan]
}

run "v5_cold_storage_ok" {
  command = plan

  variables {
    plan = { rules = { monthly = { lifecycle = { delete_after = 121, cold_storage_after = 31, opt_in_to_archive = true } } } }
  }

  assert {
    condition     = alltrue([for rule in aws_backup_plan.this["this"].rule : rule.lifecycle[0].cold_storage_after == 31 && rule.lifecycle[0].delete_after == 121])
    error_message = "cold_storage_after and delete_after must reach the rule."
  }
}

run "v5_copy_without_delete_after" {
  command = plan

  variables {
    plan = {
      rules = {
        daily = {
          lifecycle    = { delete_after = 35 }
          copy_actions = { dr = { destination_vault_arn = "arn:aws:backup:us-west-2:111122223333:backup-vault:orders-dr" } }
        }
      }
    }
  }

  expect_failures = [var.plan]
}

run "v5_copy_cold_storage_too_short" {
  command = plan

  variables {
    plan = {
      rules = {
        daily = {
          lifecycle    = { delete_after = 35 }
          copy_actions = { dr = { destination_vault_arn = "arn:aws:backup:us-west-2:111122223333:backup-vault:orders-dr", lifecycle = { delete_after = 100, cold_storage_after = 30 } } }
        }
      }
    }
  }

  expect_failures = [var.plan]
}

run "v6_continuous_long_retention" {
  command = plan

  variables {
    plan = { rules = { pitr = { enable_continuous_backup = true, lifecycle = { delete_after = 36 } } } }
  }

  expect_failures = [var.plan]
}

run "v6_continuous_cold_storage" {
  command = plan

  variables {
    plan = { rules = { pitr = { enable_continuous_backup = true, lifecycle = { delete_after = 120, cold_storage_after = 1 } } } }
  }

  expect_failures = [var.plan]
}

run "v7_rule_below_lock_minimum" {
  command = plan

  variables {
    vault_lock = { create = true, min_retention_days = 60 }
  }

  expect_failures = [var.plan]
}

run "v7_rule_above_lock_maximum" {
  command = plan

  variables {
    vault_lock = { create = true, max_retention_days = 30 }
  }

  expect_failures = [var.plan]
}

run "v8_too_many_rules" {
  command = plan

  variables {
    plan = { rules = { for index in range(11) : "rule${index}" => { lifecycle = { delete_after = 35 } } } }
  }

  expect_failures = [var.plan]
}

run "v8_no_rules" {
  command = plan

  variables {
    plan = { rules = {} }
  }

  expect_failures = [var.plan]
}

run "v8_too_many_copy_actions" {
  command = plan

  variables {
    plan = {
      rules = {
        daily = {
          lifecycle = { delete_after = 35 }
          copy_actions = {
            for index in range(6) : "dr${index}" => {
              destination_vault_arn = "arn:aws:backup:us-west-2:111122223333:backup-vault:orders-dr${index}"
              lifecycle             = { delete_after = 35 }
            }
          }
        }
      }
    }
  }

  expect_failures = [var.plan]
}

run "v8_too_many_recovery_point_tags" {
  command = plan

  variables {
    plan = {
      recovery_point_tags = { a = "1", b = "2", c = "3", d = "4" }
      rules               = { daily = { lifecycle = { delete_after = 35 }, recovery_point_tags = { e = "5", f = "6", g = "7" } } }
    }
  }

  expect_failures = [var.plan]
}

run "v8_bad_rule_name" {
  command = plan

  variables {
    plan = { rules = { Daily = { lifecycle = { delete_after = 35 } } } }
  }

  expect_failures = [var.plan]
}

run "v8_bad_copy_destination" {
  command = plan

  variables {
    plan = {
      rules = {
        daily = {
          lifecycle    = { delete_after = 35 }
          copy_actions = { dr = { destination_vault_arn = "arn:aws:s3:::orders-dr", lifecycle = { delete_after = 35 } } }
        }
      }
    }
  }

  expect_failures = [var.plan]
}

run "v8_copy_key_two_destinations" {
  command = plan

  variables {
    plan = {
      rules = {
        daily  = { lifecycle = { delete_after = 35 }, copy_actions = { dr = { destination_vault_arn = "arn:aws:backup:us-west-2:111122223333:backup-vault:orders-dr", lifecycle = { delete_after = 35 } } } }
        weekly = { lifecycle = { delete_after = 90 }, copy_actions = { dr = { destination_vault_arn = "arn:aws:backup:eu-west-1:111122223333:backup-vault:orders-dr", lifecycle = { delete_after = 90 } } } }
      }
    }
  }

  expect_failures = [var.plan]
}

run "copy_destination_other_account" {
  command = plan

  variables {
    plan = {
      rules = {
        daily = { lifecycle = { delete_after = 35 }, copy_actions = { dr = { destination_vault_arn = "arn:aws:backup:us-west-2:111122223333:backup-vault:orders-dr", lifecycle = { delete_after = 35 } } } }
      }
    }
  }

  override_data {
    target = data.aws_caller_identity.current
    values = { account_id = "caller-account" }
  }

  override_data {
    target = data.aws_kms_key.this
    values = {
      arn            = "arn:aws:kms:us-east-1:111122223333:key/1234abcd-12ab-34cd-86ef-1234567890ab"
      key_state      = "Enabled"
      enabled        = true
      key_manager    = "CUSTOMER"
      key_spec       = "SYMMETRIC_DEFAULT"
      key_usage      = "ENCRYPT_DECRYPT"
      aws_account_id = "caller-account"
    }
  }

  expect_failures = [aws_backup_plan.this]
}

run "v9_short_start_window" {
  command = plan

  variables {
    plan = { rules = { daily = { start_window = 59, lifecycle = { delete_after = 35 } } } }
  }

  expect_failures = [var.plan]
}

run "v9_rate_schedule" {
  command = plan

  variables {
    plan = { rules = { daily = { schedule = "rate(1 day)", lifecycle = { delete_after = 35 } } } }
  }

  expect_failures = [var.plan]
}

# ---------------------------------------------------------------------------------------------
# V10 to V14 selections
# ---------------------------------------------------------------------------------------------

run "selection_by_arn_and_tags" {
  command = plan

  variables {
    selections = {
      tables = {
        resources     = ["arn:aws:dynamodb:us-east-1:111122223333:table/orders*"]
        not_resources = ["arn:aws:dynamodb:us-east-1:111122223333:table/orders-scratch"]
      }
      tagged = {
        resources  = ["*"]
        conditions = { string_equals = [{ key = "aws:ResourceTag/backup", value = "daily" }] }
      }
    }
  }

  assert {
    condition     = aws_backup_selection.this["tables"].name == "tables" && aws_backup_selection.this["tables"].resources == toset(["arn:aws:dynamodb:us-east-1:111122223333:table/orders*"])
    error_message = "The selection name is the key and resources pass through."
  }

  assert {
    condition     = length(aws_backup_selection.this["tables"].condition) == 0 && length(aws_backup_selection.this["tagged"].condition) == 1
    error_message = "A condition block is rendered only when conditions are set."
  }

  assert {
    condition     = one(aws_backup_selection.this["tagged"].condition).string_equals == toset([{ key = "aws:ResourceTag/backup", value = "daily" }])
    error_message = "string_equals conditions must reach the selection."
  }
}

run "v10_empty_selection" {
  command = plan

  variables {
    selections = { empty = {} }
  }

  expect_failures = [var.selections]
}

run "v10_not_resources_alone" {
  command = plan

  variables {
    selections = { only_not = { not_resources = ["arn:aws:ec2:us-east-1:111122223333:volume/vol-0123456789abcdef0"] } }
  }

  expect_failures = [var.selections]
}

run "v10_star_without_conditions" {
  command = plan

  variables {
    selections = { everything = { resources = ["*"] } }
  }

  expect_failures = [var.selections]
}

run "v10_wildcard_not_last" {
  command = plan

  variables {
    selections = { volumes = { resources = ["arn:aws:ec2:*:111122223333:volume/vol-0123456789abcdef0"] } }
  }

  expect_failures = [var.selections]
}

run "v10_selection_without_plan" {
  command = plan

  variables {
    plan       = { create = false }
    selections = { tables = { resources = ["arn:aws:dynamodb:us-east-1:111122223333:table/orders"] } }
  }

  expect_failures = [var.selections]
}

run "v11_too_many_arns" {
  command = plan

  variables {
    selections = { volumes = { resources = [for index in range(501) : "arn:aws:ec2:us-east-1:111122223333:volume/vol-${index}"] } }
  }

  expect_failures = [var.selections]
}

run "v11_too_many_wildcard_arns" {
  command = plan

  variables {
    selections = { tables = { resources = [for index in range(31) : "arn:aws:dynamodb:us-east-1:111122223333:table/orders${index}*"] } }
  }

  expect_failures = [var.selections]
}

run "v11_too_many_conditions" {
  command = plan

  variables {
    selections = {
      tagged = {
        resources  = ["*"]
        conditions = { string_equals = [for index in range(31) : { key = "aws:ResourceTag/k${index}", value = "v" }] }
      }
    }
  }

  expect_failures = [var.selections]
}

run "v11_too_many_selections" {
  command = plan

  variables {
    selections = { for index in range(101) : "s${index}" => { resources = ["arn:aws:dynamodb:us-east-1:111122223333:table/t${index}"] } }
  }

  expect_failures = [var.selections]
}

run "v11_too_many_selections_with_conditions" {
  command = plan

  variables {
    selections = {
      for index in range(11) : "s${index}" => {
        resources  = ["*"]
        conditions = { string_equals = [{ key = "aws:ResourceTag/backup", value = "s${index}" }] }
      }
    }
  }

  expect_failures = [var.selections]
}

run "v12_bad_condition_key" {
  command = plan

  variables {
    selections = {
      tagged = {
        resources  = ["*"]
        conditions = { string_like = [{ key = "backup", value = "daily" }] }
      }
    }
  }

  expect_failures = [var.selections]
}

run "v13_s3tables_rejected" {
  command = plan

  variables {
    selections = { tables = { resources = ["arn:aws:s3tables:us-east-1:111122223333:bucket/orders"] } }
  }

  expect_failures = [var.selections]
}

run "v13_s3vectors_in_not_resources_rejected" {
  command = plan

  variables {
    selections = {
      buckets = {
        resources     = ["arn:aws:s3:::orders-*"]
        not_resources = ["arn:aws:s3vectors:us-east-1:111122223333:bucket/orders"]
      }
    }
  }

  expect_failures = [var.selections]
}

run "v14_bad_selection_name" {
  command = plan

  variables {
    selections = { "orders tables" = { resources = ["arn:aws:dynamodb:us-east-1:111122223333:table/orders"] } }
  }

  expect_failures = [var.selections]
}

# ---------------------------------------------------------------------------------------------
# V15 notifications
# ---------------------------------------------------------------------------------------------

run "notifications_on" {
  command = plan

  variables {
    notifications = { create = true, topic_arn = "arn:aws:sns:us-east-1:111122223333:backup-events" }
  }

  assert {
    condition     = aws_backup_vault_notifications.this["this"].sns_topic_arn == "arn:aws:sns:us-east-1:111122223333:backup-events" && aws_backup_vault_notifications.this["this"].backup_vault_name == "orders-dev-backup"
    error_message = "Notifications must point the vault at the topic."
  }

  assert {
    condition     = aws_backup_vault_notifications.this["this"].backup_vault_events == toset(["BACKUP_JOB_COMPLETED", "COPY_JOB_FAILED", "RESTORE_JOB_COMPLETED", "S3_BACKUP_OBJECT_FAILED", "S3_RESTORE_OBJECT_FAILED", "CONTINUOUS_BACKUP_INTERRUPTED"])
    error_message = "The default events must be the job outcome and failure events."
  }
}

run "v15_fifo_topic" {
  command = plan

  variables {
    notifications = { create = true, topic_arn = "arn:aws:sns:us-east-1:111122223333:backup-events.fifo" }
  }

  expect_failures = [var.notifications]
}

run "v15_missing_topic" {
  command = plan

  variables {
    notifications = { create = true }
  }

  expect_failures = [var.notifications]
}

run "v15_unknown_event" {
  command = plan

  variables {
    notifications = { create = true, topic_arn = "arn:aws:sns:us-east-1:111122223333:backup-events", events = ["BACKUP_JOB_FAILED"] }
  }

  expect_failures = [var.notifications]
}

run "v15_empty_events" {
  command = plan

  variables {
    notifications = { create = true, topic_arn = "arn:aws:sns:us-east-1:111122223333:backup-events", events = [] }
  }

  expect_failures = [var.notifications]
}

run "v15_topic_other_region" {
  command = plan

  variables {
    notifications = { create = true, topic_arn = "arn:aws:sns:eu-west-1:111122223333:backup-events" }
  }

  expect_failures = [aws_backup_vault_notifications.this]
}

run "v15_topic_other_account" {
  command = plan

  variables {
    notifications = { create = true, topic_arn = "arn:aws:sns:us-east-1:111122223333:backup-events" }
  }

  override_data {
    target = data.aws_caller_identity.current
    values = { account_id = "caller-account" }
  }

  override_data {
    target = data.aws_kms_key.this
    values = {
      arn            = "arn:aws:kms:us-east-1:111122223333:key/1234abcd-12ab-34cd-86ef-1234567890ab"
      key_state      = "Enabled"
      enabled        = true
      key_manager    = "CUSTOMER"
      key_spec       = "SYMMETRIC_DEFAULT"
      key_usage      = "ENCRYPT_DECRYPT"
      aws_account_id = "caller-account"
    }
  }

  expect_failures = [aws_backup_vault_notifications.this]
}

# ---------------------------------------------------------------------------------------------
# V16 restore testing
# ---------------------------------------------------------------------------------------------

run "restore_testing_on" {
  command = apply

  variables {
    restore_testing = {
      create   = true
      schedule = "cron(0 8 ? * SUN *)"
      selections = {
        ebs = {
          protected_resource_type = "EBS"
          protected_resource_arns = ["*"]
          conditions              = { string_equals = [{ key = "aws:ResourceTag/restore-test", value = "true" }] }
          validation_window_hours = 0
        }
      }
    }
  }

  assert {
    condition = alltrue([
      for selection in aws_backup_restore_testing_plan.this["this"].recovery_point_selection :
      selection.algorithm == "LATEST_WITHIN_WINDOW" && selection.recovery_point_types == toset(["SNAPSHOT"]) && selection.selection_window_days == 30 && selection.include_vaults == toset(["arn:aws:backup:us-east-1:111122223333:backup-vault:orders-dev-backup"])
    ])
    error_message = "Restore testing defaults: latest within 30 days, snapshots, this module's vault."
  }

  assert {
    condition     = aws_backup_restore_testing_plan.this["this"].start_window_hours == 24 && aws_backup_restore_testing_plan.this["this"].schedule_expression_timezone == "Etc/UTC"
    error_message = "Restore testing defaults: 24-hour start window, Etc/UTC."
  }

  assert {
    condition     = aws_backup_restore_testing_selection.this["ebs"].protected_resource_type == "EBS" && aws_backup_restore_testing_selection.this["ebs"].validation_window_hours == 0 && aws_backup_restore_testing_selection.this["ebs"].restore_testing_plan_name == "orders_dev_backup_restore"
    error_message = "The restore testing selection must carry its type, window and plan."
  }
}

run "v16_missing_schedule" {
  command = plan

  variables {
    restore_testing = {
      create     = true
      selections = { ebs = { protected_resource_type = "EBS", protected_resource_arns = ["arn:aws:ec2:us-east-1:111122223333:volume/vol-0123456789abcdef0"] } }
    }
  }

  expect_failures = [var.restore_testing]
}

run "v16_no_selections" {
  command = plan

  variables {
    restore_testing = { create = true, schedule = "cron(0 8 ? * SUN *)" }
  }

  expect_failures = [var.restore_testing]
}

run "v16_selections_while_off" {
  command = plan

  variables {
    restore_testing = {
      selections = { ebs = { protected_resource_type = "EBS", protected_resource_arns = ["arn:aws:ec2:us-east-1:111122223333:volume/vol-0123456789abcdef0"] } }
    }
  }

  expect_failures = [var.restore_testing]
}

run "v16_too_many_selections" {
  command = plan

  variables {
    restore_testing = {
      create     = true
      schedule   = "cron(0 8 ? * SUN *)"
      selections = { for index in range(31) : "s${index}" => { protected_resource_type = "EBS", protected_resource_arns = ["arn:aws:ec2:us-east-1:111122223333:volume/vol-${index}"] } }
    }
  }

  expect_failures = [var.restore_testing]
}

run "v16_bad_type" {
  command = plan

  variables {
    restore_testing = {
      create     = true
      schedule   = "cron(0 8 ? * SUN *)"
      selections = { redshift = { protected_resource_type = "Redshift", protected_resource_arns = ["arn:aws:redshift:us-east-1:111122223333:cluster:orders"] } }
    }
  }

  expect_failures = [var.restore_testing]
}

run "v16_star_without_conditions" {
  command = plan

  variables {
    restore_testing = {
      create     = true
      schedule   = "cron(0 8 ? * SUN *)"
      selections = { ebs = { protected_resource_type = "EBS", protected_resource_arns = ["*"] } }
    }
  }

  expect_failures = [var.restore_testing]
}

run "v16_too_many_arns" {
  command = plan

  variables {
    restore_testing = {
      create     = true
      schedule   = "cron(0 8 ? * SUN *)"
      selections = { ebs = { protected_resource_type = "EBS", protected_resource_arns = [for index in range(31) : "arn:aws:ec2:us-east-1:111122223333:volume/vol-${index}"] } }
    }
  }

  expect_failures = [var.restore_testing]
}

run "v16_bad_condition_key" {
  command = plan

  variables {
    restore_testing = {
      create   = true
      schedule = "cron(0 8 ? * SUN *)"
      selections = {
        ebs = {
          protected_resource_type = "EBS"
          protected_resource_arns = ["*"]
          conditions              = { string_equals = [{ key = "restore-test", value = "true" }] }
        }
      }
    }
  }

  expect_failures = [var.restore_testing]
}

run "v16_validation_window" {
  command = plan

  variables {
    restore_testing = {
      create     = true
      schedule   = "cron(0 8 ? * SUN *)"
      selections = { ebs = { protected_resource_type = "EBS", protected_resource_arns = ["arn:aws:ec2:us-east-1:111122223333:volume/vol-0123456789abcdef0"], validation_window_hours = 169 } }
    }
  }

  expect_failures = [var.restore_testing]
}

run "v16_start_window" {
  command = plan

  variables {
    restore_testing = {
      create             = true
      schedule           = "cron(0 8 ? * SUN *)"
      start_window_hours = 0
      selections         = { ebs = { protected_resource_type = "EBS", protected_resource_arns = ["arn:aws:ec2:us-east-1:111122223333:volume/vol-0123456789abcdef0"] } }
    }
  }

  expect_failures = [var.restore_testing]
}

run "v16_selection_window" {
  command = plan

  variables {
    restore_testing = {
      create                = true
      schedule              = "cron(0 8 ? * SUN *)"
      selection_window_days = 366
      selections            = { ebs = { protected_resource_type = "EBS", protected_resource_arns = ["arn:aws:ec2:us-east-1:111122223333:volume/vol-0123456789abcdef0"] } }
    }
  }

  expect_failures = [var.restore_testing]
}

run "v16_bad_selection_name" {
  command = plan

  variables {
    restore_testing = {
      create     = true
      schedule   = "cron(0 8 ? * SUN *)"
      selections = { "ebs-volumes" = { protected_resource_type = "EBS", protected_resource_arns = ["arn:aws:ec2:us-east-1:111122223333:volume/vol-0123456789abcdef0"] } }
    }
  }

  expect_failures = [var.restore_testing]
}

run "v16_empty_include_vaults" {
  command = plan

  variables {
    restore_testing = {
      create         = true
      schedule       = "cron(0 8 ? * SUN *)"
      include_vaults = []
      selections     = { ebs = { protected_resource_type = "EBS", protected_resource_arns = ["arn:aws:ec2:us-east-1:111122223333:volume/vol-0123456789abcdef0"] } }
    }
  }

  expect_failures = [var.restore_testing]
}

run "v16_bad_algorithm" {
  command = plan

  variables {
    restore_testing = {
      create     = true
      schedule   = "cron(0 8 ? * SUN *)"
      algorithm  = "OLDEST"
      selections = { ebs = { protected_resource_type = "EBS", protected_resource_arns = ["arn:aws:ec2:us-east-1:111122223333:volume/vol-0123456789abcdef0"] } }
    }
  }

  expect_failures = [var.restore_testing]
}

run "v16_bad_recovery_point_type" {
  command = plan

  variables {
    restore_testing = {
      create               = true
      schedule             = "cron(0 8 ? * SUN *)"
      recovery_point_types = ["INCREMENTAL"]
      selections           = { ebs = { protected_resource_type = "EBS", protected_resource_arns = ["arn:aws:ec2:us-east-1:111122223333:volume/vol-0123456789abcdef0"] } }
    }
  }

  expect_failures = [var.restore_testing]
}

# ---------------------------------------------------------------------------------------------
# V17 role
# ---------------------------------------------------------------------------------------------

run "v17_existing_role_without_arn" {
  command = plan

  variables {
    role = { create = false }
  }

  expect_failures = [var.role]
}

run "v17_create_role_with_arn" {
  command = plan

  variables {
    role = { create = true, arn = "arn:aws:iam::111122223333:role/backup-operator" }
  }

  expect_failures = [var.role]
}

run "v17_bad_role_arn" {
  command = plan

  variables {
    role = { create = false, arn = "arn:aws:iam::111122223333:policy/backup-operator" }
  }

  expect_failures = [var.role]
}

run "v17_role_other_partition" {
  command = plan

  variables {
    role = { create = false, arn = "arn:aws-cn:iam::111122223333:role/backup-operator" }
  }

  expect_failures = [data.aws_partition.current]
}

# ---------------------------------------------------------------------------------------------
# Alarms and V18
# ---------------------------------------------------------------------------------------------

run "alarms_on" {
  command = apply

  variables {
    alarms = {
      create        = true
      sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:ops-alerts"
      thresholds    = { backup_jobs_failed = 2, copy_jobs_failed_dr = 3 }
      disabled      = ["recovery_points_partial"]
    }
    plan = {
      rules = {
        daily = {
          lifecycle    = { delete_after = 35 }
          copy_actions = { dr = { destination_vault_arn = "arn:aws:backup:us-west-2:111122223333:backup-vault:orders-dr", lifecycle = { delete_after = 35 } } }
        }
      }
    }
    restore_testing = {
      create     = true
      schedule   = "cron(0 8 ? * SUN *)"
      selections = { ebs = { protected_resource_type = "EBS", protected_resource_arns = ["arn:aws:ec2:us-east-1:111122223333:volume/vol-0123456789abcdef0"] } }
    }
  }

  assert {
    condition     = keys(local.alarms) == sort(["backup_jobs_failed", "backup_jobs_expired", "recovery_points_expired", "copy_jobs_failed_dr", "restore_jobs_failed_ebs"])
    error_message = "Alarm keys must be the four vault keys minus disabled ones, one per copy key and one per restore selection."
  }

  assert {
    condition     = local.alarms["backup_jobs_failed"].dimensions == tomap({ BackupVaultName = "orders-dev-backup" }) && local.alarms["backup_jobs_failed"].metric_name == "NumberOfBackupJobsFailed" && local.alarms["backup_jobs_failed"].namespace == "AWS/Backup"
    error_message = "backup_jobs_failed must watch AWS/Backup NumberOfBackupJobsFailed for this vault."
  }

  assert {
    condition     = local.alarms["copy_jobs_failed_dr"].dimensions == tomap({ BackupVaultName = "orders-dr" }) && local.alarms["copy_jobs_failed_dr"].metric_name == "NumberOfCopyJobsFailed" && local.alarms["copy_jobs_failed_dr"].threshold == 3
    error_message = "copy_jobs_failed_dr must watch NumberOfCopyJobsFailed for the destination vault with the overridden threshold."
  }

  assert {
    condition     = local.alarms["restore_jobs_failed_ebs"].dimensions == tomap({ ResourceType = "EBS" }) && local.alarms["restore_jobs_failed_ebs"].metric_name == "NumberOfRestoreJobsFailed"
    error_message = "restore_jobs_failed_ebs must watch NumberOfRestoreJobsFailed for EBS."
  }

  assert {
    condition = alltrue([
      for key, alarm in local.alarms :
      alarm.statistic == "Sum" && alarm.period == 3600 && alarm.evaluation_periods == 1 && alarm.comparison_operator == "GreaterThanOrEqualToThreshold" && alarm.treat_missing_data == "notBreaching" && alarm.threshold == lookup({ backup_jobs_failed = 2, copy_jobs_failed_dr = 3 }, key, 1)
    ])
    error_message = "Every alarm must use Sum over 3600 s, 1 period, >= threshold (default 1), notBreaching."
  }

  assert {
    condition     = length(output.alarm_arns) == 5
    error_message = "alarm_arns must list the five alarms."
  }
}

run "alarms_without_topic_warns" {
  command = plan

  variables {
    alarms = { create = true }
  }

  expect_failures = [check.alarms_have_a_topic]
}

run "v18_unknown_disabled_key" {
  command = plan

  variables {
    alarms = { create = true, disabled = ["dlq_visible_messages"] }
  }

  expect_failures = [var.alarms]
}

run "v18_unknown_threshold_key" {
  command = plan

  variables {
    alarms = { create = true, thresholds = { copy_jobs_failed_dr = 2 } }
  }

  expect_failures = [var.alarms]
}

# ---------------------------------------------------------------------------------------------
# V19 tags and labels
# ---------------------------------------------------------------------------------------------

run "v19_too_many_tags" {
  command = plan

  variables {
    tags = { for index in range(47) : "tag${index}" => "v" }
  }

  expect_failures = [var.tags]
}

run "bad_environment" {
  command = plan

  variables {
    environment = "production"
  }

  expect_failures = [var.environment]
}

run "bad_application" {
  command = plan

  variables {
    application = "orders.api"
  }

  expect_failures = [var.application]
}

run "bad_name" {
  command = plan

  variables {
    name = "backup vault"
  }

  expect_failures = [var.name]
}
