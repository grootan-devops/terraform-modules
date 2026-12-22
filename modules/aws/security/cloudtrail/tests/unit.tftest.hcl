mock_provider "aws" {
  mock_resource "aws_cloudtrail" {
    defaults = {
      arn         = "arn:aws:cloudtrail:us-east-1:111122223333:trail/shop-dev-audit"
      name        = "shop-dev-audit"
      home_region = "us-east-1"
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
  application    = "shop"
  environment    = "dev"
  name           = "audit"
  kms_key_arn    = "arn:aws:kms:us-east-1:111122223333:key/1234abcd-12ab-34cd-86ef-1234567890ab"
  s3_bucket_name = "shop-dev-cloudtrail-logs"
}

# ---------------------------------------------------------------------------
# Defaults: management events only, multi-Region, validation on, KMS on the trail
# ---------------------------------------------------------------------------

run "defaults" {
  command = apply

  assert {
    condition     = aws_cloudtrail.this.name == "shop-dev-audit"
    error_message = "The trail name must be <application>-<environment>-<name>."
  }

  assert {
    condition     = aws_cloudtrail.this.is_multi_region_trail == true && aws_cloudtrail.this.enable_log_file_validation == true
    error_message = "The trail must be multi-Region with log file validation on by default."
  }

  assert {
    condition     = aws_cloudtrail.this.kms_key_id == "arn:aws:kms:us-east-1:111122223333:key/1234abcd-12ab-34cd-86ef-1234567890ab"
    error_message = "The trail must be encrypted with kms_key_arn."
  }

  assert {
    condition     = aws_cloudtrail.this.tags == tomap({ Application = "shop", Environment = "dev", Name = "shop-dev-audit", ManagedBy = "Terraform" })
    error_message = "The trail must carry the four mandatory tags."
  }

  assert {
    condition     = output.bucket_policy_statements["CloudTrailWrite"].resource_suffixes == ["/AWSLogs/111122223333/*"]
    error_message = "The write statement must scope to AWSLogs/<account>/ at the bucket root when no prefix is set."
  }
}

# ---------------------------------------------------------------------------
# Key prefix and data events flow into the trail and the bucket statements
# ---------------------------------------------------------------------------

run "data_events_and_prefix" {
  command = apply

  variables {
    s3_key_prefix = "trail"
    data_events = {
      s3_object_bucket_arns = ["arn:aws:s3:::shop-dev-orders/"]
      lambda_function_arns  = ["arn:aws:lambda:us-east-1:111122223333:function:shop-dev-ingest"]
    }
  }

  assert {
    condition     = output.bucket_policy_statements["CloudTrailWrite"].resource_suffixes == ["/trail/AWSLogs/111122223333/*"]
    error_message = "The write statement must follow s3_key_prefix."
  }

  assert {
    condition     = output.bucket_policy_statements["CloudTrailAclCheck"].conditions[0].values == ["arn:aws:cloudtrail:us-east-1:111122223333:trail/shop-dev-audit"]
    error_message = "The ACL statement must be scoped to the trail ARN built from the name and Region."
  }
}

run "kms_arn_with_invalid_alias_fails" {
  command = plan

  variables {
    kms_key_arn = "alias/shop-dev"
  }

  expect_failures = [var.kms_key_arn]
}

run "bad_bucket_name_fails" {
  command = plan

  variables {
    s3_bucket_name = "Shop_Dev"
  }

  expect_failures = [var.s3_bucket_name]
}

run "data_event_arn_without_slash_fails" {
  command = plan

  variables {
    data_events = {
      s3_object_bucket_arns = ["arn:aws:s3:::shop-dev-orders"]
    }
  }

  expect_failures = [var.data_events]
}
