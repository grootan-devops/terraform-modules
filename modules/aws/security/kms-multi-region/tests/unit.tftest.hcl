mock_provider "aws" {
  mock_resource "aws_kms_replica_key" {
    defaults = {
      arn    = "arn:aws:kms:us-west-2:111122223333:key/mrk-0123456789abcdef0123456789abcdef"
      key_id = "mrk-0123456789abcdef0123456789abcdef"
    }
  }

  mock_resource "aws_kms_alias" {
    defaults = {
      arn = "arn:aws:kms:us-west-2:111122223333:alias/shop-prod-orders"
    }
  }

  mock_data "aws_caller_identity" {
    defaults = {
      account_id = "111122223333"
    }
  }

  mock_data "aws_region" {
    defaults = {
      name   = "us-east-1"
      region = "us-east-1"
    }
  }

  mock_data "aws_kms_key" {
    defaults = {
      arn            = "arn:aws:kms:us-east-1:111122223333:key/mrk-0123456789abcdef0123456789abcdef"
      key_state      = "Enabled"
      enabled        = true
      key_manager    = "CUSTOMER"
      key_spec       = "SYMMETRIC_DEFAULT"
      key_usage      = "ENCRYPT_DECRYPT"
      aws_account_id = "111122223333"
      multi_region   = true
    }
  }
}

mock_provider "aws" {
  alias = "replica"

  mock_resource "aws_kms_replica_key" {
    defaults = {
      arn    = "arn:aws:kms:us-west-2:111122223333:key/mrk-0123456789abcdef0123456789abcdef"
      key_id = "mrk-0123456789abcdef0123456789abcdef"
    }
  }

  mock_resource "aws_kms_alias" {
    defaults = {
      arn = "arn:aws:kms:us-west-2:111122223333:alias/shop-prod-orders"
    }
  }

  mock_data "aws_region" {
    defaults = {
      name   = "us-west-2"
      region = "us-west-2"
    }
  }
}

variables {
  application     = "shop"
  environment     = "prod"
  name            = "orders"
  primary_key_arn = "arn:aws:kms:us-east-1:111122223333:key/mrk-0123456789abcdef0123456789abcdef"
}

run "defaults" {
  command = plan

  assert {
    condition     = aws_kms_replica_key.this.primary_key_arn == "arn:aws:kms:us-east-1:111122223333:key/mrk-0123456789abcdef0123456789abcdef"
    error_message = "The replica must reference the given primary key ARN."
  }

  assert {
    condition     = aws_kms_replica_key.this.deletion_window_in_days == 30
    error_message = "deletion_window_in_days must default to 30."
  }

  assert {
    condition     = aws_kms_replica_key.this.bypass_policy_lockout_safety_check == false
    error_message = "bypass_policy_lockout_safety_check must always be false."
  }

  assert {
    condition     = aws_kms_alias.replica.name == "alias/shop-prod-orders"
    error_message = "The replica alias must be alias/<application>-<environment>-<name>."
  }

  assert {
    condition = aws_kms_replica_key.this.tags == tomap({
      Application = "shop"
      Environment = "prod"
      Name        = "shop-prod-orders-replica"
      ManagedBy   = "Terraform"
    })
    error_message = "The replica must carry the four governance tags with the -replica Name."
  }
}

run "rejects_non_mrk_primary" {
  command = plan

  variables {
    primary_key_arn = "arn:aws:kms:us-east-1:111122223333:key/1234abcd-12ab-34cd-86ef-1234567890ab"
  }

  expect_failures = [
    var.primary_key_arn,
  ]
}

run "rejects_alias_as_primary" {
  command = plan

  variables {
    primary_key_arn = "alias/shop-prod-primary"
  }

  expect_failures = [
    var.primary_key_arn,
  ]
}

run "rejects_single_region_primary" {
  command = plan

  override_data {
    target = data.aws_kms_key.primary
    values = {
      multi_region = false
    }
  }

  expect_failures = [
    data.aws_kms_key.primary,
  ]
}

run "rejects_short_deletion_window" {
  command = plan

  variables {
    deletion_window_in_days = 3
  }

  expect_failures = [
    var.deletion_window_in_days,
  ]
}

