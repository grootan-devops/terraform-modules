mock_provider "aws" {
  mock_resource "aws_iam_role" {
    defaults = {
      arn = "arn:aws:iam::111122223333:role/shop-dev-baseline-config"
    }
  }

  mock_resource "aws_config_config_rule" {
    defaults = {
      arn = "arn:aws:config:us-east-1:111122223333:config-rule/config-rule-abc123"
    }
  }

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
}

variables {
  application          = "shop"
  environment          = "dev"
  name                 = "baseline"
  kms_key_arn          = "arn:aws:kms:us-east-1:111122223333:key/1234abcd-12ab-34cd-86ef-1234567890ab"
  delivery_bucket_name = "shop-dev-config-logs"
}

# ---------------------------------------------------------------------------
# Defaults: all supported types, recorder on, no rules
# ---------------------------------------------------------------------------

run "defaults" {
  command = apply

  assert {
    condition     = aws_config_configuration_recorder.this.name == "shop-dev-baseline" && aws_config_configuration_recorder.this.recording_group[0].all_supported == true
    error_message = "The recorder must be named <application>-<environment>-<name> and record all supported types by default."
  }

  assert {
    condition     = aws_config_configuration_recorder_status.this.is_enabled == true
    error_message = "Recording must be switched on."
  }

  assert {
    condition     = aws_config_delivery_channel.this.s3_kms_key_arn == "arn:aws:kms:us-east-1:111122223333:key/1234abcd-12ab-34cd-86ef-1234567890ab"
    error_message = "Delivery must be encrypted with kms_key_arn."
  }

  assert {
    condition     = aws_iam_role.recorder.name == "shop-dev-baseline-config"
    error_message = "The recorder role name must be <rendered name>-config."
  }

  assert {
    condition     = length(output.rule_arns) == 0
    error_message = "No rules are created when rules is empty."
  }
}

# ---------------------------------------------------------------------------
# Limited recording set with rules and a delivery prefix
# ---------------------------------------------------------------------------

run "limited_recording_with_rules" {
  command = apply

  variables {
    delivery_key_prefix = "config"
    recording = {
      all_supported                 = false
      include_global_resource_types = false
      resource_types                = ["AWS::S3::Bucket"]
    }
    rules = {
      s3-public = {
        identifier     = "S3_BUCKET_PUBLIC_READ_PROHIBITED"
        description    = "No public read on buckets."
        resource_types = ["AWS::S3::Bucket"]
      }
      mfa = {
        identifier = "IAM_USER_MFA_ENABLED"
      }
    }
  }

  assert {
    condition     = aws_config_config_rule.this["s3-public"].name == "shop-dev-baseline-s3-public"
    error_message = "A rule is named <rendered name>-<key>."
  }

  assert {
    condition     = aws_config_config_rule.this["mfa"].source[0].source_identifier == "IAM_USER_MFA_ENABLED"
    error_message = "A rule must use its managed identifier."
  }

  assert {
    condition     = output.bucket_policy_statements["ConfigBucketDelivery"].resource_suffixes == ["/config/AWSLogs/111122223333/Config/*"]
    error_message = "The delivery statement must follow delivery_key_prefix."
  }
}

run "all_supported_with_types_fails" {
  command = plan

  variables {
    recording = {
      all_supported  = true
      resource_types = ["AWS::S3::Bucket"]
    }
  }

  expect_failures = [var.recording]
}

run "bad_rule_identifier_fails" {
  command = plan

  variables {
    rules = {
      bad = {
        identifier = "s3_bucket_public"
      }
    }
  }

  expect_failures = [var.rules]
}
