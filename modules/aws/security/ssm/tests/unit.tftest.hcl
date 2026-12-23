mock_provider "aws" {
  mock_resource "aws_ssm_parameter" {
    defaults = {
      arn = "arn:aws:ssm:us-east-1:111122223333:parameter/shop/dev/config/log-level"
    }
  }

  mock_resource "aws_ssm_document" {
    defaults = {
      arn = "arn:aws:ssm:us-east-1:111122223333:document/shop-dev-restart"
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
  application = "shop"
  environment = "dev"
  kms_key_arn = "arn:aws:kms:us-east-1:111122223333:key/1234abcd-12ab-34cd-86ef-1234567890ab"
  parameters = {
    "config/log-level" = { type = "String", value = "info" }
  }
  documents = {
    restart = {
      document_type   = "Command"
      document_format = "JSON"
      content         = "{\"schemaVersion\":\"2.2\"}"
    }
  }
}

run "defaults" {
  command = plan

  assert {
    condition     = aws_ssm_parameter.this["config/log-level"].name == "/shop/dev/config/log-level"
    error_message = "A parameter must be named /<application>/<environment>/<key>."
  }

  assert {
    condition     = aws_ssm_parameter.this["config/log-level"].tier == "Standard"
    error_message = "Parameters default to the Standard tier."
  }

  assert {
    condition     = aws_ssm_document.this["restart"].name == "shop-dev-restart"
    error_message = "A document must be named <application>-<environment>-<key>."
  }

  assert {
    condition     = aws_ssm_document.this["restart"].tags.ManagedBy == "Terraform"
    error_message = "Documents must carry the governance tags."
  }

  assert {
    condition     = length(aws_ssm_parameter.secure) == 0
    error_message = "With no secure_parameters, the module creates no SecureString."
  }
}

run "rejects_secure_type_in_plain_parameters" {
  command = plan

  variables {
    parameters = {
      "db/password" = { type = "SecureString", value = "x" }
    }
  }

  expect_failures = [var.parameters]
}

run "rejects_bad_document_json" {
  command = plan

  variables {
    documents = {
      restart = {
        document_type   = "Command"
        document_format = "JSON"
        content         = "{not json"
      }
    }
  }

  expect_failures = [var.documents]
}

run "rejects_long_standard_value" {
  command = plan

  variables {
    parameters = {
      big = { type = "String", value = "${join("", [for i in range(4097) : "a"])}" }
    }
  }

  expect_failures = [var.parameters]
}
