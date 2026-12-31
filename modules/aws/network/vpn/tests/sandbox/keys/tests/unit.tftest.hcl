mock_provider "aws" {
  mock_data "aws_caller_identity" {
    defaults = { account_id = "111122223333" }
  }

  mock_data "aws_region" {
    defaults = { region = "us-east-1" }
  }

  mock_data "aws_kms_key" {
    defaults = {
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
      id  = "arn:aws:secretsmanager:us-east-1:111122223333:secret:vpn-sbx-dev-keys-AbCdEf"
      arn = "arn:aws:secretsmanager:us-east-1:111122223333:secret:vpn-sbx-dev-keys-AbCdEf"
    }
  }
}

variables {
  kms_key_arn    = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111"
  secret_version = 1
}

run "keys" {
  command = apply

  assert {
    condition     = output.arn == "arn:aws:secretsmanager:us-east-1:111122223333:secret:vpn-sbx-dev-keys-AbCdEf" && aws_secretsmanager_secret_version.keys.secret_string_wo_version == 1 && aws_secretsmanager_secret_version.keys.secret_string == null
    error_message = "The helper writes the keys without saving them in the state."
  }

  assert {
    condition     = alltrue([for key in values(local.keys) : can(regex("^[ab][0-9a-f]{30}$", key))]) && length(distinct(values(local.keys))) == 2
    error_message = "Both keys must be different and have a format that a VPN takes."
  }
}
