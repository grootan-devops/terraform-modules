provider "aws" {}

variables {
  application = "ec2settings-sbx"
  environment = "dev"
  name        = "ec2"
}

run "setup_kms" {
  state_key = "kms"

  module {
    source = "../../security/kms"
  }

  variables {
    deletion_window_in_days = 7
  }
}

run "defaults" {
  variables {
    kms_key_arn = run.setup_kms.arn
  }

  assert {
    condition     = aws_ebs_default_kms_key.this[0].key_arn == run.setup_kms.arn && aws_ebs_encryption_by_default.this[0].enabled
    error_message = "AWS must take the key as the default EBS key."
  }

  assert {
    condition     = aws_ebs_snapshot_block_public_access.this[0].state == "block-new-sharing" && aws_ec2_image_block_public_access.this[0].state == "block-new-sharing" && !aws_ec2_serial_console_access.this[0].enabled
    error_message = "AWS must return the blocked states."
  }
}

run "stricter_values" {
  variables {
    kms_key_arn                      = run.setup_kms.arn
    vpc_block_public_access          = "block-ingress"
    ebs_snapshot_block_public_access = "block-all-sharing"
    instance_metadata_defaults       = { http_endpoint = "enabled", instance_metadata_tags = "disabled" }
  }

  assert {
    condition     = can(regex("^[0-9]{12}$", aws_vpc_block_public_access_options.this[0].aws_account_id))
    error_message = "AWS must accept VPC block public access."
  }

  assert {
    condition     = aws_ebs_snapshot_block_public_access.this[0].state == "block-all-sharing"
    error_message = "AWS must change the snapshot setting."
  }
}

run "aws_key_again" {
  variables {
    encryption = "aws_key"
  }

  assert {
    condition     = length(aws_ebs_default_kms_key.this) == 0 && aws_ebs_encryption_by_default.this[0].enabled
    error_message = "Removing the key must keep encryption on."
  }
}
