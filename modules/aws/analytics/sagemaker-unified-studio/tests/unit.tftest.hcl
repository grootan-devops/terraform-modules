mock_provider "aws" {
  mock_resource "aws_datazone_domain" {
    defaults = {
      id         = "dzd_4abc5defg6hi7j"
      arn        = "arn:aws:datazone:us-east-1:111122223333:domain/dzd_4abc5defg6hi7j"
      portal_url = "https://dzd-4abc5defg6hi7j.sagemaker.us-east-1.on.aws"
    }
  }

  mock_data "aws_caller_identity" {
    defaults = {
      account_id = "111122223333"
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
  application               = "shop"
  environment               = "dev"
  name                      = "analytics"
  kms_key_arn               = "arn:aws:kms:us-east-1:111122223333:key/1234abcd-12ab-34cd-86ef-1234567890ab"
  domain_execution_role_arn = "arn:aws:iam::111122223333:role/datazone-domain-execution"
}

run "v2_domain_defaults" {
  command = plan

  assert {
    condition     = aws_datazone_domain.this.domain_version == "V2"
    error_message = "The domain must be on the V2 version."
  }

  assert {
    condition     = aws_datazone_domain.this.name == "shop-dev-analytics"
    error_message = "The domain name must be the rendered name."
  }

  assert {
    condition     = aws_datazone_domain.this.kms_key_identifier == "arn:aws:kms:us-east-1:111122223333:key/1234abcd-12ab-34cd-86ef-1234567890ab"
    error_message = "The domain must be encrypted with the caller's key."
  }

  assert {
    condition     = aws_datazone_domain.this.tags["ManagedBy"] == "Terraform"
    error_message = "The ManagedBy tag must be Terraform."
  }
}

run "rejects_alias_kms_key" {
  command = plan

  variables {
    kms_key_arn = "alias/analytics"
  }

  expect_failures = [var.kms_key_arn]
}

run "rejects_name_over_64_characters" {
  command = plan

  variables {
    name = "an-analytics-domain-name-that-is-long-enough-to-pass-the-sixty-four-character-limit"
  }

  expect_failures = [var.name]
}

run "rejects_unknown_user_assignment" {
  command = plan

  variables {
    user_assignment = "SELF"
  }

  expect_failures = [var.user_assignment]
}
