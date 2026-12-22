# Sandbox integration test. Creates a real secret, its versions, a resource policy and a rotation
# configuration. Run only in a sandbox account, never in CI by default:
#
#   terraform test -test-directory=tests/sandbox \
#     -var 'sandbox_region=<region>' \
#     -var 'sandbox_kms_key_arn=<key ARN>' \
#     -var 'sandbox_second_kms_key_arn=<second key ARN>' \
#     -var 'sandbox_reader_role_arn=<role ARN>' \
#     -var 'sandbox_rotation_lambda_arn=<function ARN>'
#
# A plain `terraform test` reads only tests/*.tftest.hcl and never runs this file.
#
# Before running: create both keys with security/kms in sandbox_region (the role that runs the test
# needs kms:GenerateDataKey, kms:Decrypt and kms:Encrypt on both); create the reader role; deploy a
# rotation function (for example the AWS single-user template for a generic secret) whose execution
# role has the statements in the module README, with a resource policy for
# secretsmanager.amazonaws.com scoped by aws:SourceAccount.
#
# The values below are fake placeholders, not credentials. The test deletes the secret at the end
# (recovery window 0).
#
# Facts this file checks, from the spec:
#   Counter bump      A new counter replaces the version resource and writes a new version ID.
#   has_secret_string_wo  AWS reports a write-only value; state holds no value.
#   Resource policy   PutResourcePolicy accepts the ReaderRoles statement with block_public_policy
#                     (OQ17, OQ21: the deploying role's permissions for the public-policy check).
#   testSecret path   rotate_immediately = false runs testSecret only and the apply succeeds (OQ12:
#                     the secret already has a value; OQ22: an unqualified function ARN).
#   Key change        Changing kms_key_arn updates kms_key_id in place.
#   OQ11              A cron schedule with a 3h window is accepted.
#   OQ20              The full IAM action list of the deploying role is read from CloudTrail after
#                     the run (not asserted here).
#   Not covered here: recreation after a zero recovery window (apply with
#   secret = { recovery_window_in_days = 0 }, destroy, then apply the same name again within
#   minutes), and a cross-account or qualified (alias) function ARN (OQ22).

provider "aws" {
  region = var.sandbox_region
}

variables {
  application              = "smsbx"
  environment              = "dev"
  name                     = "itest"
  kms_key_arn              = var.sandbox_kms_key_arn
  secret_string_wo         = "sandbox-placeholder-value-1"
  secret_string_wo_version = 1
  secret = {
    description             = "Sandbox integration test secret."
    recovery_window_in_days = 0
  }
}

run "create_with_value" {
  assert {
    condition     = output.name == "smsbx-dev-itest" && output.kms_key_arn == var.sandbox_kms_key_arn
    error_message = "The secret is created with the rendered name and the caller's key."
  }

  assert {
    condition     = aws_secretsmanager_secret_version.this["this"].has_secret_string_wo
    error_message = "AWS reports a write-only value on the version."
  }

  assert {
    condition     = aws_secretsmanager_secret_version.this["this"].secret_string_wo == null && aws_secretsmanager_secret_version.this["this"].secret_string == null
    error_message = "State holds no value."
  }

  assert {
    condition     = output.version_id != null
    error_message = "A version ID is exported."
  }
}

run "counter_bump" {
  variables {
    secret_string_wo         = "sandbox-placeholder-value-2"
    secret_string_wo_version = 2
  }

  assert {
    condition     = output.version_id != run.create_with_value.version_id
    error_message = "Bumping the counter writes a new version."
  }
}

run "resource_policy" {
  variables {
    secret_string_wo         = "sandbox-placeholder-value-2"
    secret_string_wo_version = 2
    reader_role_arns = {
      reader = var.sandbox_reader_role_arn
    }
  }

  assert {
    condition     = keys(aws_secretsmanager_secret_policy.this) == ["this"] && aws_secretsmanager_secret_policy.this["this"].block_public_policy
    error_message = "The resource policy is accepted with block_public_policy."
  }
}

run "rotation_test_secret" {
  variables {
    secret_string_wo         = "sandbox-placeholder-value-2"
    secret_string_wo_version = 2
    rotation = {
      create              = true
      lambda_arn          = var.sandbox_rotation_lambda_arn
      schedule_expression = "cron(0 2 ? * SUN *)"
      duration            = "3h"
    }
  }

  assert {
    condition     = aws_secretsmanager_secret_rotation.this["this"].rotation_enabled && !aws_secretsmanager_secret_rotation.this["this"].rotate_immediately
    error_message = "Rotation is enabled after the testSecret step, without an immediate rotation."
  }
}

run "key_change" {
  variables {
    kms_key_arn              = var.sandbox_second_kms_key_arn
    secret_string_wo         = "sandbox-placeholder-value-2"
    secret_string_wo_version = 2
  }

  assert {
    condition     = aws_secretsmanager_secret.this.kms_key_id == var.sandbox_second_kms_key_arn && output.kms_key_arn == var.sandbox_second_kms_key_arn
    error_message = "Changing kms_key_arn updates the secret's key in place."
  }
}
