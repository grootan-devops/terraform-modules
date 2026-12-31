variables {
  application = "shop"
  environment = "dev"
  name        = "ec2"
  kms_key_arn = "arn:aws:kms:us-east-1:111122223333:key/1a2b3c4d-1a2b-4c3d-8e4f-1a2b3c4d5e6f"
}

mock_provider "aws" {
  mock_data "aws_caller_identity" {
    defaults = { account_id = "111122223333" }
  }

  mock_data "aws_partition" {
    defaults = { partition = "aws" }
  }

  mock_data "aws_region" {
    defaults = { region = "us-east-1" }
  }

  mock_data "aws_kms_key" {
    defaults = {
      arn            = "arn:aws:kms:us-east-1:111122223333:key/1a2b3c4d-1a2b-4c3d-8e4f-1a2b3c4d5e6f"
      aws_account_id = "111122223333"
      enabled        = true
      key_state      = "Enabled"
      key_manager    = "CUSTOMER"
      key_spec       = "SYMMETRIC_DEFAULT"
      key_usage      = "ENCRYPT_DECRYPT"
    }
  }
}

run "defaults" {
  command = plan

  assert {
    condition     = length(aws_vpc_block_public_access_options.this) == 0
    error_message = "VPC block public access must be left alone by default."
  }

  assert {
    condition     = aws_ebs_encryption_by_default.this[0].enabled && aws_ebs_default_kms_key.this[0].key_arn == var.kms_key_arn && length(data.aws_kms_key.this) == 1
    error_message = "EBS encryption by default must be on with the caller's key, and the key must be checked."
  }

  assert {
    condition     = aws_ebs_snapshot_block_public_access.this[0].state == "block-new-sharing" && aws_ec2_image_block_public_access.this[0].state == "block-new-sharing"
    error_message = "New public snapshots and AMIs must be refused."
  }

  assert {
    condition     = aws_ec2_instance_metadata_defaults.this[0].http_tokens == "required" && aws_ec2_instance_metadata_defaults.this[0].http_put_response_hop_limit == 2 && aws_ec2_instance_metadata_defaults.this[0].http_endpoint == "no-preference" && aws_ec2_instance_metadata_defaults.this[0].instance_metadata_tags == "no-preference"
    error_message = "New instances must require IMDSv2 with a hop limit of 2."
  }

  assert {
    condition     = !aws_ec2_serial_console_access.this[0].enabled
    error_message = "The serial console must be denied."
  }
}

run "vpc_block_ingress" {
  command = plan

  variables {
    vpc_block_public_access = "block-ingress"
  }

  assert {
    condition     = aws_vpc_block_public_access_options.this[0].internet_gateway_block_mode == "block-ingress"
    error_message = "The mode must reach AWS."
  }
}

run "vpc_block_bidirectional" {
  command = plan

  variables {
    vpc_block_public_access = "block-bidirectional"
  }

  assert {
    condition     = aws_vpc_block_public_access_options.this[0].internet_gateway_block_mode == "block-bidirectional"
    error_message = "The mode must reach AWS."
  }
}

run "vpc_block_off" {
  command = plan

  variables {
    vpc_block_public_access = "off"
  }

  assert {
    condition     = aws_vpc_block_public_access_options.this[0].internet_gateway_block_mode == "off"
    error_message = "off must be sent to AWS."
  }
}

run "aws_key" {
  command = plan

  variables {
    encryption  = "aws_key"
    kms_key_arn = null
  }

  assert {
    condition     = aws_ebs_encryption_by_default.this[0].enabled && length(aws_ebs_default_kms_key.this) == 0 && length(data.aws_kms_key.this) == 0
    error_message = "With aws_key encryption must be on and no key set."
  }
}

run "ebs_encryption_off" {
  command = plan

  variables {
    ebs_encryption_by_default = false
    kms_key_arn               = null
  }

  assert {
    condition     = !aws_ebs_encryption_by_default.this[0].enabled && length(aws_ebs_default_kms_key.this) == 0
    error_message = "false must turn encryption by default off."
  }
}

run "other_values" {
  command = plan

  variables {
    ebs_snapshot_block_public_access = "block-all-sharing"
    ami_block_public_access          = "unblocked"
    serial_console_access            = true
  }

  assert {
    condition     = aws_ebs_snapshot_block_public_access.this[0].state == "block-all-sharing" && aws_ec2_image_block_public_access.this[0].state == "unblocked" && aws_ec2_serial_console_access.this[0].enabled
    error_message = "Each value must reach its resource."
  }
}

run "snapshots_unblocked" {
  command = plan

  variables {
    ebs_snapshot_block_public_access = "unblocked"
  }

  assert {
    condition     = aws_ebs_snapshot_block_public_access.this[0].state == "unblocked"
    error_message = "unblocked must be sent to AWS."
  }
}

run "metadata_all_fields" {
  command = plan

  variables {
    instance_metadata_defaults = { http_tokens = "optional", http_put_response_hop_limit = 64, http_endpoint = "disabled", instance_metadata_tags = "enabled" }
  }

  assert {
    condition     = aws_ec2_instance_metadata_defaults.this[0].http_tokens == "optional" && aws_ec2_instance_metadata_defaults.this[0].http_put_response_hop_limit == 64 && aws_ec2_instance_metadata_defaults.this[0].http_endpoint == "disabled" && aws_ec2_instance_metadata_defaults.this[0].instance_metadata_tags == "enabled"
    error_message = "Every field must reach AWS."
  }
}

run "metadata_lowest_hop_limit" {
  command = plan

  variables {
    instance_metadata_defaults = { http_put_response_hop_limit = 1 }
  }

  assert {
    condition     = aws_ec2_instance_metadata_defaults.this[0].http_put_response_hop_limit == 1 && aws_ec2_instance_metadata_defaults.this[0].http_tokens == "required"
    error_message = "One field must keep the defaults of the others."
  }
}

run "metadata_only_hop_limit_without_preference" {
  command = plan

  variables {
    instance_metadata_defaults = { http_put_response_hop_limit = -1 }
  }

  assert {
    condition     = aws_ec2_instance_metadata_defaults.this[0].http_put_response_hop_limit == -1
    error_message = "-1 must be accepted."
  }
}

run "metadata_null_fields" {
  command = plan

  variables {
    instance_metadata_defaults = { http_tokens = null, http_put_response_hop_limit = null, http_endpoint = null, instance_metadata_tags = null }
  }

  assert {
    condition     = aws_ec2_instance_metadata_defaults.this[0].http_tokens == "required" && aws_ec2_instance_metadata_defaults.this[0].http_put_response_hop_limit == 2
    error_message = "A null field must behave as if it was not set."
  }
}

run "everything_left_alone" {
  command = plan

  variables {
    vpc_block_public_access          = null
    ebs_encryption_by_default        = null
    kms_key_arn                      = null
    ebs_snapshot_block_public_access = null
    ami_block_public_access          = null
    instance_metadata_defaults       = null
    serial_console_access            = null
  }

  assert {
    condition     = length(aws_vpc_block_public_access_options.this) + length(aws_ebs_encryption_by_default.this) + length(aws_ebs_default_kms_key.this) + length(aws_ebs_snapshot_block_public_access.this) + length(aws_ec2_image_block_public_access.this) + length(aws_ec2_instance_metadata_defaults.this) + length(aws_ec2_serial_console_access.this) == 0
    error_message = "Null must leave each setting alone."
  }
}

run "china_partition" {
  command = plan

  variables {
    kms_key_arn = "arn:aws-cn:kms:cn-north-1:111122223333:key/mrk-1a2b3c4d1a2b4c3d8e4f1a2b3c4d5e6f"
  }

  override_data {
    target = data.aws_partition.current
    values = { partition = "aws-cn" }
  }

  override_data {
    target = data.aws_region.current
    values = { region = "cn-north-1" }
  }

  override_data {
    target = data.aws_kms_key.this
    values = {
      arn            = "arn:aws-cn:kms:cn-north-1:111122223333:key/mrk-1a2b3c4d1a2b4c3d8e4f1a2b3c4d5e6f"
      aws_account_id = "111122223333"
      enabled        = true
      key_state      = "Enabled"
      key_manager    = "CUSTOMER"
      key_spec       = "SYMMETRIC_DEFAULT"
      key_usage      = "ENCRYPT_DECRYPT"
    }
  }

  assert {
    condition     = aws_ebs_default_kms_key.this[0].key_arn == var.kms_key_arn
    error_message = "A multi-Region key in another partition must be accepted."
  }
}

run "settings_on" {
  state_key = "toggle"

  variables {
    vpc_block_public_access = "block-ingress"
  }

  assert {
    condition     = length(aws_vpc_block_public_access_options.this) == 1 && length(aws_ebs_default_kms_key.this) == 1
    error_message = "Block public access and the default key must be set."
  }
}

run "settings_off_again" {
  state_key = "toggle"

  variables {
    encryption                 = "aws_key"
    kms_key_arn                = null
    instance_metadata_defaults = null
  }

  assert {
    condition     = length(aws_vpc_block_public_access_options.this) + length(aws_ebs_default_kms_key.this) + length(aws_ec2_instance_metadata_defaults.this) == 0 && aws_ebs_encryption_by_default.this[0].enabled
    error_message = "The removed settings must go, and encryption must stay on."
  }
}

run "environment_unknown" {
  command = plan

  variables {
    environment = "production"
  }

  expect_failures = [var.environment]
}

run "application_empty" {
  command = plan

  variables {
    application = ""
  }

  expect_failures = [var.application]
}

run "name_space" {
  command = plan

  variables {
    name = "my ec2"
  }

  expect_failures = [var.name]
}

run "vpc_mode_unknown" {
  command = plan

  variables {
    vpc_block_public_access = "block-egress"
  }

  expect_failures = [var.vpc_block_public_access]
}

run "encryption_off_is_not_a_value" {
  command = plan

  variables {
    encryption  = "off"
    kms_key_arn = null
  }

  expect_failures = [var.encryption]
}

run "key_missing" {
  command = plan

  variables {
    kms_key_arn = null
  }

  expect_failures = [var.kms_key_arn]
}

run "key_with_aws_key" {
  command = plan

  variables {
    encryption = "aws_key"
  }

  expect_failures = [var.kms_key_arn]
}

run "key_with_encryption_off" {
  command = plan

  variables {
    ebs_encryption_by_default = false
  }

  expect_failures = [var.kms_key_arn]
}

run "key_with_encryption_left_alone" {
  command = plan

  variables {
    ebs_encryption_by_default = null
  }

  expect_failures = [var.kms_key_arn]
}

run "key_id" {
  command = plan

  variables {
    kms_key_arn = "11111111-1111-4111-8111-111111111111"
  }

  expect_failures = [var.kms_key_arn]
}

run "key_alias" {
  command = plan

  variables {
    kms_key_arn = "arn:aws:kms:us-east-1:111122223333:alias/ebs"
  }

  expect_failures = [var.kms_key_arn]
}

run "key_disabled" {
  command = plan

  override_data {
    target = data.aws_kms_key.this
    values = {
      arn            = "arn:aws:kms:us-east-1:111122223333:key/1a2b3c4d-1a2b-4c3d-8e4f-1a2b3c4d5e6f"
      aws_account_id = "111122223333"
      enabled        = false
      key_state      = "Disabled"
      key_manager    = "CUSTOMER"
      key_spec       = "SYMMETRIC_DEFAULT"
      key_usage      = "ENCRYPT_DECRYPT"
    }
  }

  expect_failures = [data.aws_kms_key.this]
}

run "key_of_aws" {
  command = plan

  override_data {
    target = data.aws_kms_key.this
    values = {
      arn            = "arn:aws:kms:us-east-1:111122223333:key/1a2b3c4d-1a2b-4c3d-8e4f-1a2b3c4d5e6f"
      aws_account_id = "111122223333"
      enabled        = true
      key_state      = "Enabled"
      key_manager    = "AWS"
      key_spec       = "SYMMETRIC_DEFAULT"
      key_usage      = "ENCRYPT_DECRYPT"
    }
  }

  expect_failures = [data.aws_kms_key.this]
}

run "key_asymmetric" {
  command = plan

  override_data {
    target = data.aws_kms_key.this
    values = {
      arn            = "arn:aws:kms:us-east-1:111122223333:key/1a2b3c4d-1a2b-4c3d-8e4f-1a2b3c4d5e6f"
      aws_account_id = "111122223333"
      enabled        = true
      key_state      = "Enabled"
      key_manager    = "CUSTOMER"
      key_spec       = "RSA_2048"
      key_usage      = "ENCRYPT_DECRYPT"
    }
  }

  expect_failures = [data.aws_kms_key.this]
}

run "key_for_signing" {
  command = plan

  override_data {
    target = data.aws_kms_key.this
    values = {
      arn            = "arn:aws:kms:us-east-1:111122223333:key/1a2b3c4d-1a2b-4c3d-8e4f-1a2b3c4d5e6f"
      aws_account_id = "111122223333"
      enabled        = true
      key_state      = "Enabled"
      key_manager    = "CUSTOMER"
      key_spec       = "SYMMETRIC_DEFAULT"
      key_usage      = "SIGN_VERIFY"
    }
  }

  expect_failures = [data.aws_kms_key.this]
}

run "key_of_another_account" {
  command = plan

  override_data {
    target = data.aws_caller_identity.current
    values = { account_id = "444455556666" }
  }

  expect_failures = [data.aws_kms_key.this]
}

run "key_of_another_region" {
  command = plan

  override_data {
    target = data.aws_region.current
    values = { region = "eu-west-1" }
  }

  expect_failures = [data.aws_kms_key.this]
}

run "snapshot_state_unknown" {
  command = plan

  variables {
    ebs_snapshot_block_public_access = "blocked"
  }

  expect_failures = [var.ebs_snapshot_block_public_access]
}

run "ami_state_unknown" {
  command = plan

  variables {
    ami_block_public_access = "block-all-sharing"
  }

  expect_failures = [var.ami_block_public_access]
}

run "metadata_tokens_unknown" {
  command = plan

  variables {
    instance_metadata_defaults = { http_tokens = "v2" }
  }

  expect_failures = [var.instance_metadata_defaults]
}

run "metadata_hop_limit_zero" {
  command = plan

  variables {
    instance_metadata_defaults = { http_put_response_hop_limit = 0 }
  }

  expect_failures = [var.instance_metadata_defaults]
}

run "metadata_hop_limit_too_high" {
  command = plan

  variables {
    instance_metadata_defaults = { http_put_response_hop_limit = 65 }
  }

  expect_failures = [var.instance_metadata_defaults]
}

run "metadata_hop_limit_fraction" {
  command = plan

  variables {
    instance_metadata_defaults = { http_put_response_hop_limit = 1.5 }
  }

  expect_failures = [var.instance_metadata_defaults]
}

run "metadata_endpoint_unknown" {
  command = plan

  variables {
    instance_metadata_defaults = { http_endpoint = "on" }
  }

  expect_failures = [var.instance_metadata_defaults]
}

run "metadata_tags_unknown" {
  command = plan

  variables {
    instance_metadata_defaults = { instance_metadata_tags = "on" }
  }

  expect_failures = [var.instance_metadata_defaults]
}

run "metadata_without_any_preference" {
  command = plan

  variables {
    instance_metadata_defaults = { http_tokens = "no-preference", http_put_response_hop_limit = -1 }
  }

  expect_failures = [var.instance_metadata_defaults]
}
