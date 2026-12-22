mock_provider "aws" {
  mock_resource "aws_securitylake_data_lake" {
    defaults = {
      arn           = "arn:aws:securitylake:us-east-1:111122223333:data-lake/default"
      s3_bucket_arn = "arn:aws:s3:::aws-security-data-lake-us-east-1-abc"
    }
  }

  mock_resource "aws_securitylake_subscriber" {
    defaults = {
      arn                 = "arn:aws:securitylake:us-east-1:111122223333:subscriber/analytics"
      subscriber_endpoint = "https://endpoint.example"
      role_arn            = "arn:aws:iam::111122223333:role/AmazonSecurityLake-Provider-analytics"
      resource_share_arn  = "arn:aws:ram:us-east-1:111122223333:resource-share/abc"
    }
  }

  mock_data "aws_caller_identity" {
    defaults = {
      account_id = "111122223333"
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
  application                 = "shop"
  environment                 = "dev"
  kms_key_arn                 = "arn:aws:kms:us-east-1:111122223333:key/1234abcd-12ab-34cd-86ef-1234567890ab"
  meta_store_manager_role_arn = "arn:aws:iam::111122223333:role/shop-dev-security-lake-metastore"
}

run "defaults_no_sources" {
  command = plan

  assert {
    condition     = aws_securitylake_data_lake.this.configuration[0].region == "us-east-1"
    error_message = "The data lake region must come from the provider region."
  }

  assert {
    condition     = length(aws_securitylake_aws_log_source.this) == 0 && length(aws_securitylake_subscriber.this) == 0
    error_message = "With no log_sources or subscribers, the module creates neither."
  }

  assert {
    condition     = aws_securitylake_data_lake.this.tags.ManagedBy == "Terraform" && aws_securitylake_data_lake.this.tags.Name == "shop-dev-security-lake"
    error_message = "The data lake must carry the governance tags."
  }
}

run "sources_and_subscriber" {
  command = plan

  variables {
    expiration_days = 365
    log_sources = {
      VPC_FLOW = { regions = ["us-east-1"] }
    }
    subscribers = {
      analytics = {
        account_id  = "444455556666"
        external_id = "shop-dev-analytics"
        sources     = ["VPC_FLOW"]
      }
    }
  }

  assert {
    condition     = aws_securitylake_aws_log_source.this["VPC_FLOW"].source[0].source_name == "VPC_FLOW"
    error_message = "Each log_sources key must become an AWS log source with the same name."
  }

  assert {
    condition     = aws_securitylake_subscriber.this["analytics"].subscriber_identity[0].principal == "444455556666"
    error_message = "The subscriber principal must be the subscriber account ID."
  }
}

run "rejects_alias_key" {
  command = plan

  variables {
    kms_key_arn = "alias/shop-dev"
  }

  expect_failures = [var.kms_key_arn]
}

run "rejects_unknown_log_source" {
  command = plan

  variables {
    log_sources = {
      NOT_A_SOURCE = { regions = ["us-east-1"] }
    }
  }

  expect_failures = [var.log_sources]
}

run "rejects_bad_expiry" {
  command = plan

  variables {
    expiration_days = 0
  }

  expect_failures = [var.expiration_days]
}
