mock_provider "aws" {
  mock_resource "aws_guardduty_detector" {
    defaults = {
      id         = "0123456789abcdef0123456789abcdef"
      account_id = "111122223333"
    }
  }

  mock_resource "aws_guardduty_publishing_destination" {
    defaults = {
      id = "abcdef0123456789abcdef0123456789"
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
}

variables {
  application         = "shop"
  environment         = "dev"
  name                = "threat"
  kms_key_arn         = "arn:aws:kms:us-east-1:111122223333:key/1234abcd-12ab-34cd-86ef-1234567890ab"
  findings_bucket_arn = "arn:aws:s3:::shop-dev-guardduty-findings"
}

# ---------------------------------------------------------------------------
# Defaults: detector on, five features enabled, export to the bucket
# ---------------------------------------------------------------------------

run "defaults" {
  command = apply

  assert {
    condition     = aws_guardduty_detector.this.enable == true && aws_guardduty_detector.this.finding_publishing_frequency == "FIFTEEN_MINUTES"
    error_message = "The detector must be enabled with 15-minute publishing by default."
  }

  assert {
    condition     = length(aws_guardduty_detector_feature.this) == 5 && aws_guardduty_detector_feature.this["S3_DATA_EVENTS"].status == "ENABLED"
    error_message = "The five default features must be managed and enabled."
  }

  assert {
    condition     = aws_guardduty_publishing_destination.this.destination_arn == "arn:aws:s3:::shop-dev-guardduty-findings" && aws_guardduty_publishing_destination.this.destination_type == "S3"
    error_message = "Findings must export to findings_bucket_arn as an S3 destination."
  }

  assert {
    condition     = output.bucket_policy_statements["GuardDutyPutFindings"].conditions[1].values == ["arn:aws:guardduty:us-east-1:111122223333:detector/0123456789abcdef0123456789abcdef"]
    error_message = "The bucket statements must be scoped to this detector ARN."
  }

  assert {
    condition     = aws_guardduty_detector.this.tags == tomap({ Application = "shop", Environment = "dev", Name = "shop-dev-threat", ManagedBy = "Terraform" })
    error_message = "The detector must carry the four mandatory tags."
  }
}

# ---------------------------------------------------------------------------
# Runtime monitoring with agent options, and a disabled feature
# ---------------------------------------------------------------------------

run "runtime_monitoring_options" {
  command = apply

  variables {
    finding_publishing_frequency = "ONE_HOUR"
    features = {
      RUNTIME_MONITORING = {
        status = "ENABLED"
        additional_configuration = {
          EKS_ADDON_MANAGEMENT = "ENABLED"
          EC2_AGENT_MANAGEMENT = "ENABLED"
        }
      }
      LAMBDA_NETWORK_LOGS = {
        status = "DISABLED"
      }
    }
  }

  assert {
    condition     = aws_guardduty_detector.this.finding_publishing_frequency == "ONE_HOUR"
    error_message = "finding_publishing_frequency must follow the input."
  }

  assert {
    condition     = aws_guardduty_detector_feature.this["LAMBDA_NETWORK_LOGS"].status == "DISABLED"
    error_message = "A feature status must follow the input."
  }

  assert {
    condition     = output.features["RUNTIME_MONITORING"] == "ENABLED"
    error_message = "The features output must list the managed features."
  }
}

run "bad_kms_alias_fails" {
  command = plan

  variables {
    kms_key_arn = "alias/shop-dev-threat"
  }

  expect_failures = [var.kms_key_arn]
}

run "agent_option_on_wrong_feature_fails" {
  command = plan

  variables {
    features = {
      S3_DATA_EVENTS = {
        additional_configuration = {
          EC2_AGENT_MANAGEMENT = "ENABLED"
        }
      }
    }
  }

  expect_failures = [var.features]
}
