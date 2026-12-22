# Plan only, mock provider, account 111122223333. The KMS key and the file system get their
# computed values at plan (override_during = plan) so the wiring can be compared. Subnets, the VPC
# and the security group do not, so their IDs stay unknown at plan: the plan succeeding proves the
# EFS for_each keys do not depend on unknown values (spec R3).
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
      region      = "us-east-1"
      name        = "us-east-1"
      description = "US East (N. Virginia)"
      endpoint    = "ec2.us-east-1.amazonaws.com"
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

  mock_data "aws_availability_zones" {
    defaults = {
      names    = ["us-east-1a", "us-east-1b", "us-east-1c", "us-east-1d"]
      zone_ids = ["use1-az1", "use1-az2", "use1-az3", "use1-az4"]
    }
  }

  mock_resource "aws_kms_key" {
    override_during = plan
    defaults = {
      arn    = "arn:aws:kms:us-east-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"
      key_id = "0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"
    }
  }

  mock_resource "aws_efs_file_system" {
    override_during = plan
    defaults = {
      id       = "fs-0123456789abcdef0"
      arn      = "arn:aws:elasticfilesystem:us-east-1:111122223333:file-system/fs-0123456789abcdef0"
      dns_name = "fs-0123456789abcdef0.efs.us-east-1.amazonaws.com"
    }
  }
}

run "efs_on_vpc_with_own_backup" {
  command = plan

  assert {
    condition     = length(output.efs.mount_target_ids) == length(output.private_subnet_ids) && length(output.private_subnet_ids) == 3
    error_message = "One mount target label per VPC private subnet (3), planned while the subnet IDs are unknown."
  }

  # Not asserted here: module.efs.kms_key_arn == module.kms.arn. The EFS key check
  # (data.aws_kms_key.this) takes a key that is created in the same run, so Terraform defers the read
  # to apply and the value is unknown at plan. An override_data with override_during = plan does not
  # help because the read is skipped, not mocked. It needs an apply run (mocks only); the unit test
  # asserts kms_key_arn == the key it was given.

  assert {
    condition     = contains(output.backup_selection_resources, output.efs.arn)
    error_message = "The storage/backup selection contains the file system ARN."
  }

  # security/kms does not output its rendered key policy, so KP2 is asserted on the input list.
  assert {
    condition     = output.kms_service_principals.efs.service == "elasticfilesystem.amazonaws.com" && output.kms_service_principals.efs.source_accounts == ["111122223333"]
    error_message = "The key policy input names the EFS service principal (KP2), scoped to the account."
  }
}
