# Composition test, mock provider only: integration/sns allows the vault to publish (publisher
# type backup) and storage/backup sends vault notifications to the topic. Runs use
# command = apply so the module outputs are known when asserted.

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

  mock_data "aws_iam_policy_document" {
    defaults = {
      json = "{\"Version\":\"2012-10-17\",\"Statement\":[]}"
    }
  }

  mock_resource "aws_sns_topic" {
    defaults = {
      arn = "arn:aws:sns:us-east-1:111122223333:shop-dev-backup-events"
    }
  }

  mock_resource "aws_backup_vault" {
    defaults = {
      arn = "arn:aws:backup:us-east-1:111122223333:backup-vault:shop-dev-orders"
    }
  }

  mock_resource "aws_backup_plan" {
    defaults = {
      arn = "arn:aws:backup:us-east-1:111122223333:backup-plan:11111111-2222-3333-4444-555555555555"
      id  = "11111111-2222-3333-4444-555555555555"
    }
  }

  mock_resource "aws_iam_role" {
    defaults = {
      arn = "arn:aws:iam::111122223333:role/shop-dev-orders-backup"
    }
  }
}

run "topic_and_vault_compose_without_a_cycle" {
  command = apply

  assert {
    condition     = output.vault_arn == "arn:aws:backup:us-east-1:111122223333:backup-vault:shop-dev-orders"
    error_message = "The vault ARN must reach the topic's publishers."
  }

  assert {
    condition     = output.topic_arn == "arn:aws:sns:us-east-1:111122223333:shop-dev-backup-events"
    error_message = "The topic ARN must reach the vault notifications."
  }

  assert {
    condition     = output.topic_kms_key_arn == var.kms_key_arn && output.vault_kms_key_arn == var.kms_key_arn
    error_message = "Both modules must use the composed key."
  }
}
