# Unit tests for security/secrets-manager. Mock provider only: no credentials, no AWS calls.
# Example account 111122223333, Region us-east-1. Every secret value below is a fake placeholder.

mock_provider "aws" {
  mock_data "aws_caller_identity" {
    defaults = {
      account_id = "111122223333"
      arn        = "arn:aws:iam::111122223333:role/terraform"
      user_id    = "AROAEXAMPLEID:terraform"
    }
  }

  mock_data "aws_partition" {
    defaults = {
      partition          = "aws"
      dns_suffix         = "amazonaws.com"
      reverse_dns_prefix = "com.amazonaws"
    }
  }

  mock_data "aws_kms_key" {
    defaults = {
      arn            = "arn:aws:kms:us-east-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"
      key_state      = "Enabled"
      enabled        = true
      key_manager    = "CUSTOMER"
      key_spec       = "SYMMETRIC_DEFAULT"
      key_usage      = "ENCRYPT_DECRYPT"
      aws_account_id = "111122223333"
    }
  }

  mock_resource "aws_secretsmanager_secret" {
    defaults = {
      id  = "arn:aws:secretsmanager:us-east-1:111122223333:secret:orders-dev-db-AbCdEf"
      arn = "arn:aws:secretsmanager:us-east-1:111122223333:secret:orders-dev-db-AbCdEf"
    }
  }

  mock_resource "aws_secretsmanager_secret_version" {
    defaults = {
      version_id = "11111111-2222-3333-4444-555555555555"
    }
  }
}

variables {
  application = "orders"
  environment = "dev"
  name        = "db"
  kms_key_arn = "arn:aws:kms:us-east-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"
}

# ---------------------------------------------------------------------------------------------
# B1 defaults and outputs
# ---------------------------------------------------------------------------------------------

run "defaults" {
  command = plan

  assert {
    condition     = aws_secretsmanager_secret.this.name == "orders-dev-db"
    error_message = "The secret is named <application>-<environment>-<name>."
  }

  assert {
    condition     = aws_secretsmanager_secret.this.kms_key_id == "arn:aws:kms:us-east-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"
    error_message = "kms_key_id is the key ARN read back from KMS."
  }

  assert {
    condition     = aws_secretsmanager_secret.this.recovery_window_in_days == 30 && aws_secretsmanager_secret.this.description == null
    error_message = "Defaults: 30-day recovery window, no description."
  }

  assert {
    condition     = aws_secretsmanager_secret.this.type == null && length(aws_secretsmanager_secret.this.replica) == 0 && aws_secretsmanager_secret.this.force_overwrite_replica_secret == null
    error_message = "No managed external secret type or replica is set."
  }

  assert {
    condition     = length(aws_secretsmanager_secret_version.this) == 0 && length(aws_secretsmanager_secret_policy.this) == 0 && length(aws_secretsmanager_secret_rotation.this) == 0
    error_message = "By default no version, resource policy or rotation is created."
  }

  assert {
    condition     = aws_secretsmanager_secret.this.tags == tomap({ Application = "orders", Environment = "dev", Name = "orders-dev-db", ManagedBy = "Terraform" })
    error_message = "The secret carries exactly the four governance tags by default."
  }
}

run "key_id_accepted" {
  command = plan

  variables {
    kms_key_arn = "0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"
  }

  assert {
    condition     = aws_secretsmanager_secret.this.kms_key_id == "arn:aws:kms:us-east-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"
    error_message = "A key ID is accepted and kms_key_id is set from the resolved key ARN."
  }
}

run "outputs_shape" {
  command = apply

  assert {
    condition     = output.id == "arn:aws:secretsmanager:us-east-1:111122223333:secret:orders-dev-db-AbCdEf" && output.arn == output.id
    error_message = "id and arn are the secret ARN."
  }

  assert {
    condition     = output.name == "orders-dev-db"
    error_message = "name is the rendered name."
  }

  assert {
    condition     = output.kms_key_arn == "arn:aws:kms:us-east-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"
    error_message = "kms_key_arn is set and is the key ARN."
  }

  assert {
    condition     = output.version_id == null
    error_message = "version_id is null when no value is written."
  }
}

# ---------------------------------------------------------------------------------------------
# B2, B3 tags and naming
# ---------------------------------------------------------------------------------------------

run "governance_tags_win" {
  command = plan

  variables {
    tags = {
      Name        = "override"
      Application = "override"
      Environment = "override"
      ManagedBy   = "override"
      CostCentre  = "cc-1"
    }
  }

  assert {
    condition     = aws_secretsmanager_secret.this.tags == tomap({ Application = "orders", Environment = "dev", Name = "orders-dev-db", ManagedBy = "Terraform", CostCentre = "cc-1" })
    error_message = "Caller tags are added, governance tags win."
  }
}

run "tags_42_pass" {
  command = plan

  variables {
    tags = { for index in range(42) : "key${index}" => "value" }
  }

  assert {
    condition     = length(aws_secretsmanager_secret.this.tags) == 46
    error_message = "42 caller tags plus the 4 governance tags fit the 46-tag cap."
  }
}

run "tags_46_with_governance_keys_pass" {
  command = plan

  variables {
    tags = merge({ for index in range(42) : "key${index}" => "value" }, { Name = "override", Application = "override", Environment = "override", ManagedBy = "override" })
  }

  assert {
    condition     = length(aws_secretsmanager_secret.this.tags) == 46
    error_message = "Caller keys that repeat a governance key are counted once."
  }
}

# 43 distinct caller keys plus the 4 governance tags are 47 keys. Every key and value is valid,
# so only the cap fails.
run "tags_too_many_fails" {
  command = plan

  variables {
    tags = { for index in range(43) : "key${index}" => "value" }
  }

  expect_failures = [var.tags]
}

run "tags_aws_prefix_fails" {
  command = plan

  variables {
    tags = { "aws:reserved" = "x" }
  }

  expect_failures = [var.tags]
}

run "tags_bad_character_fails" {
  command = plan

  variables {
    tags = { team = "a|b" }
  }

  expect_failures = [var.tags]
}

run "path_name_accepted" {
  command = plan

  variables {
    name = "db/master+user=1@x.y_z"
  }

  assert {
    condition     = aws_secretsmanager_secret.this.name == "orders-dev-db/master+user=1@x.y_z"
    error_message = "Every character of the secret name set is accepted in name."
  }
}

run "name_charset_fails" {
  command = plan

  variables {
    name = "db password"
  }

  expect_failures = [var.name]
}

run "name_empty_fails" {
  command = plan

  variables {
    name = ""
  }

  expect_failures = [var.name]
}

run "application_charset_fails" {
  command = plan

  variables {
    application = "orders!"
  }

  expect_failures = [var.application]
}

run "rendered_name_256_pass" {
  command = plan

  variables {
    name = replace(format("%245s", ""), " ", "n")
  }

  assert {
    condition     = length(aws_secretsmanager_secret.this.name) == 256
    error_message = "A rendered name of 256 characters is accepted."
  }
}

run "rendered_name_too_long_fails" {
  command = plan

  variables {
    name = replace(format("%246s", ""), " ", "n")
  }

  expect_failures = [var.name]
}

# ---------------------------------------------------------------------------------------------
# B4 environment is a label
# ---------------------------------------------------------------------------------------------

run "environment_prod_same_defaults" {
  command = plan

  variables {
    environment = "prod"
  }

  assert {
    condition     = aws_secretsmanager_secret.this.name == "orders-prod-db" && aws_secretsmanager_secret.this.recovery_window_in_days == 30 && length(aws_secretsmanager_secret_rotation.this) == 0 && length(aws_secretsmanager_secret_policy.this) == 0
    error_message = "prod changes only the name and tag; every default is the same as dev."
  }
}

run "environment_qa_fails" {
  command = plan

  variables {
    environment = "qa"
  }

  expect_failures = [var.environment]
}

# ---------------------------------------------------------------------------------------------
# B5 KMS key: input form and the inline key check
# ---------------------------------------------------------------------------------------------

# kms_key_arn = null is rejected by nullable = false before any validation runs ("required
# variable may not be set to null"). Terraform reports that as a hard error, not a checkable
# failure, so expect_failures cannot catch it and a null run would abort this file. The empty
# string is the checkable form of a missing key.
run "kms_empty_fails" {
  command = plan

  variables {
    kms_key_arn = ""
  }

  expect_failures = [var.kms_key_arn]
}

run "kms_alias_fails" {
  command = plan

  variables {
    kms_key_arn = "alias/aws/secretsmanager"
  }

  expect_failures = [var.kms_key_arn]
}

run "kms_alias_arn_fails" {
  command = plan

  variables {
    kms_key_arn = "arn:aws:kms:us-east-1:111122223333:alias/orders"
  }

  expect_failures = [var.kms_key_arn]
}

run "kms_disabled_fails" {
  command = plan

  override_data {
    target = data.aws_kms_key.this
    values = {
      arn            = "arn:aws:kms:us-east-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"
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

run "kms_pending_deletion_fails" {
  command = plan

  override_data {
    target = data.aws_kms_key.this
    values = {
      arn            = "arn:aws:kms:us-east-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"
      key_state      = "PendingDeletion"
      enabled        = false
      key_manager    = "CUSTOMER"
      key_spec       = "SYMMETRIC_DEFAULT"
      key_usage      = "ENCRYPT_DECRYPT"
      aws_account_id = "111122223333"
    }
  }

  expect_failures = [data.aws_kms_key.this]
}

run "kms_aws_managed_fails" {
  command = plan

  override_data {
    target = data.aws_kms_key.this
    values = {
      arn            = "arn:aws:kms:us-east-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"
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

run "kms_rsa_fails" {
  command = plan

  override_data {
    target = data.aws_kms_key.this
    values = {
      arn            = "arn:aws:kms:us-east-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"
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

run "kms_hmac_fails" {
  command = plan

  override_data {
    target = data.aws_kms_key.this
    values = {
      arn            = "arn:aws:kms:us-east-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"
      key_state      = "Enabled"
      enabled        = true
      key_manager    = "CUSTOMER"
      key_spec       = "HMAC_256"
      key_usage      = "GENERATE_VERIFY_MAC"
      aws_account_id = "111122223333"
    }
  }

  expect_failures = [data.aws_kms_key.this]
}

# Only the example account appears in this file: the caller runs in a different (mocked, non-ID)
# account, so the key in 111122223333 is in another account than the caller.
run "kms_other_account_fails" {
  command = plan

  override_data {
    target = data.aws_caller_identity.current
    values = {
      account_id = "caller-account"
      arn        = "arn:aws:iam::caller-account:role/terraform"
      user_id    = "AROAEXAMPLEID:terraform"
    }
  }

  expect_failures = [data.aws_kms_key.this]
}

# ---------------------------------------------------------------------------------------------
# Secret settings
# ---------------------------------------------------------------------------------------------

run "secret_settings" {
  command = plan

  variables {
    secret = {
      description             = "Database password for orders."
      recovery_window_in_days = 7
    }
  }

  assert {
    condition     = aws_secretsmanager_secret.this.description == "Database password for orders." && aws_secretsmanager_secret.this.recovery_window_in_days == 7
    error_message = "description and recovery_window_in_days are passed through."
  }
}

run "recovery_window_zero_pass" {
  command = plan

  variables {
    secret = {
      recovery_window_in_days = 0
    }
  }

  assert {
    condition     = aws_secretsmanager_secret.this.recovery_window_in_days == 0
    error_message = "0 (delete without recovery) is accepted."
  }
}

run "recovery_window_1_fails" {
  command = plan

  variables {
    secret = {
      recovery_window_in_days = 1
    }
  }

  expect_failures = [var.secret]
}

run "recovery_window_6_fails" {
  command = plan

  variables {
    secret = {
      recovery_window_in_days = 6
    }
  }

  expect_failures = [var.secret]
}

run "recovery_window_31_fails" {
  command = plan

  variables {
    secret = {
      recovery_window_in_days = 31
    }
  }

  expect_failures = [var.secret]
}

run "recovery_window_fraction_fails" {
  command = plan

  variables {
    secret = {
      recovery_window_in_days = 7.5
    }
  }

  expect_failures = [var.secret]
}

run "description_too_long_fails" {
  command = plan

  variables {
    secret = {
      description = replace(format("%2049s", ""), " ", "d")
    }
  }

  expect_failures = [var.secret]
}

# ---------------------------------------------------------------------------------------------
# Write-only value
# ---------------------------------------------------------------------------------------------

run "write_only_value" {
  command = apply

  variables {
    secret_string_wo         = "placeholder-not-a-real-secret"
    secret_string_wo_version = 1
  }

  assert {
    condition     = keys(aws_secretsmanager_secret_version.this) == ["this"]
    error_message = "A value with a counter creates the version at key \"this\"."
  }

  assert {
    condition     = aws_secretsmanager_secret_version.this["this"].secret_string_wo == null
    error_message = "The write-only value is not stored in state."
  }

  assert {
    condition     = aws_secretsmanager_secret_version.this["this"].secret_string == null && aws_secretsmanager_secret_version.this["this"].secret_binary == null
    error_message = "secret_string and secret_binary are never set."
  }

  assert {
    condition     = aws_secretsmanager_secret_version.this["this"].secret_string_wo_version == 1
    error_message = "The counter is stored in state."
  }

  assert {
    condition     = aws_secretsmanager_secret_version.this["this"].secret_id == output.id
    error_message = "The version is written to this secret."
  }

  assert {
    condition     = output.version_id == "11111111-2222-3333-4444-555555555555"
    error_message = "version_id is exported when a value is written."
  }

  assert {
    condition = alltrue([
      for value in [output.id, output.arn, output.name, output.kms_key_arn, output.version_id] :
      value != "placeholder-not-a-real-secret" && !strcontains(value, "placeholder-not-a-real-secret")
    ])
    error_message = "No output holds or contains the value."
  }
}

run "no_value_no_version" {
  command = plan

  assert {
    condition     = length(aws_secretsmanager_secret_version.this) == 0
    error_message = "Without a value and counter no version is created."
  }
}

run "value_without_counter_fails" {
  command = plan

  variables {
    secret_string_wo = "placeholder-not-a-real-secret"
  }

  expect_failures = [var.secret_string_wo_version]
}

run "counter_without_value_fails" {
  command = plan

  variables {
    secret_string_wo_version = 1
  }

  expect_failures = [var.secret_string_wo_version]
}

run "empty_value_fails" {
  command = plan

  variables {
    secret_string_wo         = ""
    secret_string_wo_version = 1
  }

  expect_failures = [var.secret_string_wo]
}

run "value_65536_pass" {
  command = plan

  variables {
    secret_string_wo         = replace(format("%65536s", ""), " ", "a")
    secret_string_wo_version = 1
  }

  assert {
    condition     = length(aws_secretsmanager_secret_version.this) == 1
    error_message = "A value of 65536 characters is accepted."
  }
}

run "value_too_long_fails" {
  command = plan

  variables {
    secret_string_wo         = replace(format("%65537s", ""), " ", "a")
    secret_string_wo_version = 1
  }

  expect_failures = [var.secret_string_wo]
}

# 32,769 two-byte characters are 65,538 bytes: under the character count, over the byte limit.
run "value_multibyte_too_long_fails" {
  command = plan

  variables {
    secret_string_wo         = replace(format("%32769s", ""), " ", "é")
    secret_string_wo_version = 1
  }

  expect_failures = [var.secret_string_wo]
}

# Byte limit boundary: 32,768 two-byte characters are exactly 65,536 bytes and pass.
run "value_multibyte_65536_bytes_pass" {
  command = plan

  variables {
    secret_string_wo         = replace(format("%32768s", ""), " ", "é")
    secret_string_wo_version = 1
  }

  assert {
    condition     = length(aws_secretsmanager_secret_version.this) == 1
    error_message = "A value of 32,768 two-byte characters (65,536 bytes) is accepted."
  }
}

run "fractional_counter_fails" {
  command = plan

  variables {
    secret_string_wo         = "placeholder-not-a-real-secret"
    secret_string_wo_version = 1.5
  }

  expect_failures = [var.secret_string_wo_version]
}

# ---------------------------------------------------------------------------------------------
# B6, B7 reader resource policy
# ---------------------------------------------------------------------------------------------

run "policy_off_by_default" {
  command = plan

  assert {
    condition     = length(aws_secretsmanager_secret_policy.this) == 0
    error_message = "No resource policy without reader_role_arns."
  }
}

run "policy_shape" {
  command = plan

  variables {
    reader_role_arns = {
      api    = "arn:aws:iam::111122223333:role/orders-dev-api"
      worker = "arn:aws:iam::111122223333:role/service/orders-dev-worker"
    }
  }

  assert {
    condition     = keys(aws_secretsmanager_secret_policy.this) == ["this"] && aws_secretsmanager_secret_policy.this["this"].block_public_policy == true
    error_message = "reader_role_arns creates the policy at key \"this\" with block_public_policy = true."
  }

  assert {
    condition = jsondecode(aws_secretsmanager_secret_policy.this["this"].policy) == {
      Version = "2012-10-17"
      Statement = [
        {
          Sid    = "ReaderRoles"
          Effect = "Allow"
          Principal = {
            AWS = ["arn:aws:iam::111122223333:role/orders-dev-api", "arn:aws:iam::111122223333:role/service/orders-dev-worker"]
          }
          Action   = "secretsmanager:GetSecretValue"
          Resource = "*"
        },
      ]
    }
    error_message = "The policy has one statement: the listed roles may call GetSecretValue on this secret, nothing else."
  }
}

run "reader_user_arn_fails" {
  command = plan

  variables {
    reader_role_arns = {
      human = "arn:aws:iam::111122223333:user/alice"
    }
  }

  expect_failures = [var.reader_role_arns]
}

run "reader_sns_arn_fails" {
  command = plan

  variables {
    reader_role_arns = {
      topic = "arn:aws:sns:us-east-1:111122223333:orders"
    }
  }

  expect_failures = [var.reader_role_arns]
}

run "reader_wildcard_fails" {
  command = plan

  variables {
    reader_role_arns = {
      everyone = "*"
    }
  }

  expect_failures = [var.reader_role_arns]
}

# The caller and its key run in a different (mocked, non-ID) account, so a reader role in
# 111122223333 is a cross-account reader.
run "reader_cross_account_fails" {
  command = plan

  override_data {
    target = data.aws_caller_identity.current
    values = {
      account_id = "caller-account"
      arn        = "arn:aws:iam::caller-account:role/terraform"
      user_id    = "AROAEXAMPLEID:terraform"
    }
  }

  override_data {
    target = data.aws_kms_key.this
    values = {
      arn            = "arn:aws:kms:us-east-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"
      key_state      = "Enabled"
      enabled        = true
      key_manager    = "CUSTOMER"
      key_spec       = "SYMMETRIC_DEFAULT"
      key_usage      = "ENCRYPT_DECRYPT"
      aws_account_id = "caller-account"
    }
  }

  variables {
    reader_role_arns = {
      partner = "arn:aws:iam::111122223333:role/reader"
    }
  }

  expect_failures = [aws_secretsmanager_secret_policy.this]
}

run "reader_other_partition_fails" {
  command = plan

  variables {
    reader_role_arns = {
      gov = "arn:aws-us-gov:iam::111122223333:role/reader"
    }
  }

  expect_failures = [aws_secretsmanager_secret_policy.this]
}

run "policy_too_long_fails" {
  command = plan

  variables {
    reader_role_arns = { for index in range(300) : "reader${index}" => "arn:aws:iam::111122223333:role/orders-dev-reader-with-a-long-role-name-${index}" }
  }

  expect_failures = [aws_secretsmanager_secret_policy.this]
}

# ---------------------------------------------------------------------------------------------
# Rotation
# ---------------------------------------------------------------------------------------------

run "rotation_off_by_default" {
  command = plan

  assert {
    condition     = length(aws_secretsmanager_secret_rotation.this) == 0
    error_message = "rotation.create defaults to false: no rotation resource."
  }
}

run "rotation_on" {
  command = plan

  variables {
    secret_string_wo         = "placeholder-not-a-real-secret"
    secret_string_wo_version = 1
    rotation = {
      create                   = true
      lambda_arn               = "arn:aws:lambda:us-east-1:111122223333:function:orders-dev-rotator"
      automatically_after_days = 30
    }
  }

  assert {
    condition     = keys(aws_secretsmanager_secret_rotation.this) == ["this"]
    error_message = "rotation.create = true creates the rotation at key \"this\"."
  }

  assert {
    condition     = aws_secretsmanager_secret_rotation.this["this"].rotate_immediately == false
    error_message = "rotate_immediately defaults to false (only testSecret runs at apply)."
  }

  assert {
    condition     = aws_secretsmanager_secret_rotation.this["this"].rotation_lambda_arn == "arn:aws:lambda:us-east-1:111122223333:function:orders-dev-rotator"
    error_message = "The caller's function ARN is used."
  }

  assert {
    condition     = aws_secretsmanager_secret_rotation.this["this"].rotation_rules[0].automatically_after_days == 30 && aws_secretsmanager_secret_rotation.this["this"].rotation_rules[0].schedule_expression == null && aws_secretsmanager_secret_rotation.this["this"].rotation_rules[0].duration == null
    error_message = "Only automatically_after_days is set in rotation_rules."
  }

  assert {
    condition     = aws_secretsmanager_secret_rotation.this["this"].external_secret_rotation_role_arn == null && length(aws_secretsmanager_secret_rotation.this["this"].external_secret_rotation_metadata) == 0
    error_message = "The managed external secret rotation arguments are left unset."
  }
}

run "rotation_rate_hours_with_window" {
  command = plan

  variables {
    rotation = {
      create              = true
      lambda_arn          = "arn:aws:lambda:us-east-1:111122223333:function:orders-dev-rotator:live"
      schedule_expression = "rate(4 hours)"
      duration            = "4h"
      rotate_immediately  = true
    }
  }

  assert {
    condition     = aws_secretsmanager_secret_rotation.this["this"].rotation_rules[0].schedule_expression == "rate(4 hours)" && aws_secretsmanager_secret_rotation.this["this"].rotation_rules[0].duration == "4h" && aws_secretsmanager_secret_rotation.this["this"].rotation_rules[0].automatically_after_days == null
    error_message = "schedule_expression and duration are passed through."
  }

  assert {
    condition     = aws_secretsmanager_secret_rotation.this["this"].rotate_immediately == true
    error_message = "rotate_immediately = true is passed through."
  }
}

run "rotation_cron_pass" {
  command = plan

  variables {
    rotation = {
      create              = true
      lambda_arn          = "arn:aws:lambda:us-east-1:111122223333:function:orders-dev-rotator"
      schedule_expression = "cron(0 1 ? 1/3 SUN#1 *)"
      duration            = "3h"
    }
  }

  assert {
    condition     = aws_secretsmanager_secret_rotation.this["this"].rotation_rules[0].schedule_expression == "cron(0 1 ? 1/3 SUN#1 *)"
    error_message = "A cron expression from the AWS examples is accepted."
  }
}

run "rotation_cron_hour_step_pass" {
  command = plan

  variables {
    rotation = {
      create              = true
      lambda_arn          = "arn:aws:lambda:us-east-1:111122223333:function:orders-dev-rotator"
      schedule_expression = "cron(0 8/8 * * ? *)"
    }
  }

  assert {
    condition     = length(aws_secretsmanager_secret_rotation.this) == 1
    error_message = "An hour increment of 8 is accepted."
  }
}

run "rotation_cron_4_hour_list_pass" {
  command = plan

  variables {
    rotation = {
      create              = true
      lambda_arn          = "arn:aws:lambda:us-east-1:111122223333:function:orders-dev-rotator"
      schedule_expression = "cron(0 2,6,10,14,18,22 * * ? *)"
      duration            = "2h"
    }
  }

  assert {
    condition     = aws_secretsmanager_secret_rotation.this["this"].rotation_rules[0].schedule_expression == "cron(0 2,6,10,14,18,22 * * ? *)"
    error_message = "A 4-hour cadence (4 hours apart, also across midnight) is accepted."
  }
}

run "rotation_rate_days_pass" {
  command = plan

  variables {
    rotation = {
      create              = true
      lambda_arn          = "arn:aws:lambda:us-east-1:111122223333:function:orders-dev-rotator"
      schedule_expression = "rate(999 days)"
      duration            = "24h"
    }
  }

  assert {
    condition     = length(aws_secretsmanager_secret_rotation.this) == 1
    error_message = "rate(999 days) with a 24h window is accepted."
  }
}

run "rotation_no_schedule_fails" {
  command = plan

  variables {
    rotation = {
      create     = true
      lambda_arn = "arn:aws:lambda:us-east-1:111122223333:function:orders-dev-rotator"
    }
  }

  expect_failures = [var.rotation]
}

run "rotation_two_schedules_fails" {
  command = plan

  variables {
    rotation = {
      create                   = true
      lambda_arn               = "arn:aws:lambda:us-east-1:111122223333:function:orders-dev-rotator"
      automatically_after_days = 30
      schedule_expression      = "rate(30 days)"
    }
  }

  expect_failures = [var.rotation]
}

run "rotation_no_lambda_fails" {
  command = plan

  variables {
    rotation = {
      create                   = true
      automatically_after_days = 30
    }
  }

  expect_failures = [var.rotation]
}

run "rotation_bad_lambda_arn_fails" {
  command = plan

  variables {
    rotation = {
      create                   = true
      lambda_arn               = "arn:aws:iam::111122223333:role/orders-dev-rotator"
      automatically_after_days = 30
    }
  }

  expect_failures = [var.rotation]
}

run "rotation_days_zero_fails" {
  command = plan

  variables {
    rotation = {
      create                   = true
      lambda_arn               = "arn:aws:lambda:us-east-1:111122223333:function:orders-dev-rotator"
      automatically_after_days = 0
    }
  }

  expect_failures = [var.rotation]
}

run "rotation_days_1001_fails" {
  command = plan

  variables {
    rotation = {
      create                   = true
      lambda_arn               = "arn:aws:lambda:us-east-1:111122223333:function:orders-dev-rotator"
      automatically_after_days = 1001
    }
  }

  expect_failures = [var.rotation]
}

run "rotation_cron_minute_fails" {
  command = plan

  variables {
    rotation = {
      create              = true
      lambda_arn          = "arn:aws:lambda:us-east-1:111122223333:function:orders-dev-rotator"
      schedule_expression = "cron(5 8 * * ? *)"
    }
  }

  expect_failures = [var.rotation]
}

run "rotation_cron_year_fails" {
  command = plan

  variables {
    rotation = {
      create              = true
      lambda_arn          = "arn:aws:lambda:us-east-1:111122223333:function:orders-dev-rotator"
      schedule_expression = "cron(0 8 * * ? 2027)"
    }
  }

  expect_failures = [var.rotation]
}

run "rotation_cron_no_question_mark_fails" {
  command = plan

  variables {
    rotation = {
      create              = true
      lambda_arn          = "arn:aws:lambda:us-east-1:111122223333:function:orders-dev-rotator"
      schedule_expression = "cron(0 8 * * * *)"
    }
  }

  expect_failures = [var.rotation]
}

run "rotation_cron_two_question_marks_fails" {
  command = plan

  variables {
    rotation = {
      create              = true
      lambda_arn          = "arn:aws:lambda:us-east-1:111122223333:function:orders-dev-rotator"
      schedule_expression = "cron(0 8 ? * ? *)"
    }
  }

  expect_failures = [var.rotation]
}

run "rotation_cron_hour_step_fails" {
  command = plan

  variables {
    rotation = {
      create              = true
      lambda_arn          = "arn:aws:lambda:us-east-1:111122223333:function:orders-dev-rotator"
      schedule_expression = "cron(0 0/2 * * ? *)"
    }
  }

  expect_failures = [var.rotation]
}

run "rotation_cron_every_hour_fails" {
  command = plan

  variables {
    rotation = {
      create              = true
      lambda_arn          = "arn:aws:lambda:us-east-1:111122223333:function:orders-dev-rotator"
      schedule_expression = "cron(0 * * * ? *)"
    }
  }

  expect_failures = [var.rotation]
}

run "rotation_cron_hour_list_gap_fails" {
  command = plan

  variables {
    rotation = {
      create              = true
      lambda_arn          = "arn:aws:lambda:us-east-1:111122223333:function:orders-dev-rotator"
      schedule_expression = "cron(0 0,1,2 * * ? *)"
    }
  }

  expect_failures = [var.rotation]
}

# Just under the boundary: one 3-hour gap (1 to 4); every other gap, and the wrap from 20 to 1
# (5 hours), is at least 4 hours.
run "rotation_cron_3_hour_gap_fails" {
  command = plan

  variables {
    rotation = {
      create              = true
      lambda_arn          = "arn:aws:lambda:us-east-1:111122223333:function:orders-dev-rotator"
      schedule_expression = "cron(0 1,4,8,12,16,20 * * ? *)"
    }
  }

  expect_failures = [var.rotation]
}

# Fails only across midnight: 2 to 23 is 21 hours, but 23 to 2 the next day is 3 hours.
run "rotation_cron_midnight_wrap_fails" {
  command = plan

  variables {
    rotation = {
      create              = true
      lambda_arn          = "arn:aws:lambda:us-east-1:111122223333:function:orders-dev-rotator"
      schedule_expression = "cron(0 2,23 * * ? *)"
    }
  }

  expect_failures = [var.rotation]
}

run "rotation_rate_3_hours_fails" {
  command = plan

  variables {
    rotation = {
      create              = true
      lambda_arn          = "arn:aws:lambda:us-east-1:111122223333:function:orders-dev-rotator"
      schedule_expression = "rate(3 hours)"
    }
  }

  expect_failures = [var.rotation]
}

run "rotation_rate_1000_days_fails" {
  command = plan

  variables {
    rotation = {
      create              = true
      lambda_arn          = "arn:aws:lambda:us-east-1:111122223333:function:orders-dev-rotator"
      schedule_expression = "rate(1000 days)"
    }
  }

  expect_failures = [var.rotation]
}

run "rotation_rate_bad_unit_fails" {
  command = plan

  variables {
    rotation = {
      create              = true
      lambda_arn          = "arn:aws:lambda:us-east-1:111122223333:function:orders-dev-rotator"
      schedule_expression = "rate(30 minutes)"
    }
  }

  expect_failures = [var.rotation]
}

run "rotation_duration_longer_than_interval_fails" {
  command = plan

  variables {
    rotation = {
      create              = true
      lambda_arn          = "arn:aws:lambda:us-east-1:111122223333:function:orders-dev-rotator"
      schedule_expression = "rate(6 hours)"
      duration            = "7h"
    }
  }

  expect_failures = [var.rotation]
}

run "rotation_duration_format_fails" {
  command = plan

  variables {
    rotation = {
      create                   = true
      lambda_arn               = "arn:aws:lambda:us-east-1:111122223333:function:orders-dev-rotator"
      automatically_after_days = 30
      duration                 = "3 hours"
    }
  }

  expect_failures = [var.rotation]
}

run "rotation_duration_zero_fails" {
  command = plan

  variables {
    rotation = {
      create                   = true
      lambda_arn               = "arn:aws:lambda:us-east-1:111122223333:function:orders-dev-rotator"
      automatically_after_days = 30
      duration                 = "0h"
    }
  }

  expect_failures = [var.rotation]
}

run "rotation_duration_25h_fails" {
  command = plan

  variables {
    rotation = {
      create                   = true
      lambda_arn               = "arn:aws:lambda:us-east-1:111122223333:function:orders-dev-rotator"
      automatically_after_days = 30
      duration                 = "25h"
    }
  }

  expect_failures = [var.rotation]
}
