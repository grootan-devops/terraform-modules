# Composition test: security/kms + security/iam/role + security/secrets-manager. Mock
# provider only (no credentials, no AWS calls), example account 111122223333. The secret value is a fake
# placeholder.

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

  mock_data "aws_region" {
    defaults = {
      region = "us-east-1"
      name   = "us-east-1"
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

  mock_resource "aws_kms_key" {
    defaults = {
      arn    = "arn:aws:kms:us-east-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"
      key_id = "0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"
    }
  }

  mock_resource "aws_kms_alias" {
    defaults = {
      arn = "arn:aws:kms:us-east-1:111122223333:alias/orders-dev-secrets"
    }
  }

  mock_resource "aws_iam_role" {
    defaults = {
      arn = "arn:aws:iam::111122223333:role/orders-dev-api"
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
  secret_value = "placeholder-not-a-real-secret"
}

run "role_feeds_policy_plan" {
  command = plan

  # ARNs known at plan for this run only, so the wiring can be checked without an apply.
  override_resource {
    target          = module.reader_role.aws_iam_role.this
    override_during = plan
    values = {
      arn = "arn:aws:iam::111122223333:role/orders-dev-api"
    }
  }

  override_resource {
    target          = module.kms.aws_kms_key.this
    override_during = plan
    values = {
      arn    = "arn:aws:kms:us-east-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"
      key_id = "0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"
    }
  }

  assert {
    condition     = output.reader_role_arn == "arn:aws:iam::111122223333:role/orders-dev-api"
    error_message = "The reader role from security/iam/role is in the caller's account, so the secret's same-account precondition on the resource policy passes at plan."
  }

  assert {
    condition     = output.kms_key_arn == "arn:aws:kms:us-east-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"
    error_message = "security/kms creates the key whose ARN is passed to the secret."
  }
}

# The secret's key check (data.aws_kms_key) reads a key created in the same plan, so Terraform
# defers it to apply. This run applies in memory against the mock provider only.
run "key_feeds_secret" {
  command = apply

  assert {
    condition     = output.secret.kms_key_arn == output.kms_key_arn
    error_message = "The secret module reads back the key created by security/kms and sets it as the secret's kms_key_id."
  }

  assert {
    condition     = output.secret.name == "orders-dev-db" && output.secret.arn == "arn:aws:secretsmanager:us-east-1:111122223333:secret:orders-dev-db-AbCdEf"
    error_message = "The secret is created with the rendered name."
  }

  assert {
    condition     = output.secret.version_id == "11111111-2222-3333-4444-555555555555"
    error_message = "The write-only value is written once (counter 1) and only the version ID is exported."
  }
}
