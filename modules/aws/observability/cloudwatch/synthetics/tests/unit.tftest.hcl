mock_provider "aws" {
  mock_resource "aws_synthetics_canary" {
    defaults = {
      arn = "arn:aws:synthetics:us-east-1:111122223333:canary:shop-dev-homepage"
      id  = "shop-dev-homepage"
    }
  }

  mock_resource "aws_iam_role" {
    defaults = {
      arn = "arn:aws:iam::111122223333:role/shop-dev-homepage-canary"
      id  = "shop-dev-homepage-canary"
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
  application          = "shop"
  environment          = "dev"
  name                 = "homepage"
  kms_key_arn          = "arn:aws:kms:us-east-1:111122223333:key/1234abcd-12ab-34cd-86ef-1234567890ab"
  artifact_s3_location = "s3://shop-dev-canary-artifacts/homepage"
  code = {
    s3_bucket = "shop-dev-canary-scripts"
    s3_key    = "homepage/canary.zip"
    handler   = "index.handler"
  }
}

run "defaults" {
  command = plan

  assert {
    condition     = aws_synthetics_canary.this.name == "shop-dev-homepage"
    error_message = "A canary name within 21 characters must equal the rendered name."
  }

  assert {
    condition     = aws_synthetics_canary.this.artifact_config[0].s3_encryption[0].encryption_mode == "SSE-KMS"
    error_message = "Artifacts must be encrypted with SSE-KMS."
  }

  assert {
    condition     = aws_synthetics_canary.this.schedule[0].expression == "rate(1 hour)"
    error_message = "The default schedule must be rate(1 hour)."
  }

  assert {
    condition     = aws_synthetics_canary.this.run_config[0].active_tracing == false
    error_message = "X-Ray must be off by default."
  }

  assert {
    condition     = output.role_arn == "arn:aws:iam::111122223333:role/shop-dev-homepage-canary"
    error_message = "The execution role must come from security/iam/role."
  }
}

run "long_name_is_truncated" {
  command = plan

  variables {
    application = "storefront"
    environment = "staging"
    name        = "checkout-flow"
  }

  assert {
    condition     = length(aws_synthetics_canary.this.name) <= 21
    error_message = "A canary name must be at most 21 characters."
  }
}

run "tracing_passthrough" {
  command = plan

  variables {
    active_tracing = true
  }

  assert {
    condition     = aws_synthetics_canary.this.run_config[0].active_tracing == true
    error_message = "active_tracing must pass through."
  }
}

run "invalid_kms_alias_rejected" {
  command = plan

  variables {
    kms_key_arn = "alias/shop-dev"
  }

  expect_failures = [var.kms_key_arn]
}

run "invalid_artifact_location_rejected" {
  command = plan

  variables {
    artifact_s3_location = "shop-dev-canary-artifacts"
  }

  expect_failures = [var.artifact_s3_location]
}

run "invalid_runtime_rejected" {
  command = plan

  variables {
    runtime_version = "nodejs-puppeteer-9.1"
  }

  expect_failures = [var.runtime_version]
}

run "memory_step_rejected" {
  command = plan

  variables {
    memory_in_mb = 1000
  }

  expect_failures = [var.memory_in_mb]
}

run "uppercase_name_rejected" {
  command = plan

  variables {
    name = "Homepage"
  }

  expect_failures = [var.name]
}

run "script_must_be_zip" {
  command = plan

  variables {
    code = {
      s3_bucket = "shop-dev-canary-scripts"
      s3_key    = "homepage/canary.js"
      handler   = "index.handler"
    }
  }

  expect_failures = [var.code]
}
