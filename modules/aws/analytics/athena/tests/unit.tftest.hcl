mock_provider "aws" {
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

  mock_resource "aws_athena_workgroup" {
    defaults = {
      arn = "arn:aws:athena:us-east-1:111122223333:workgroup/shop-dev-analysts"
    }
  }

  mock_resource "aws_athena_data_catalog" {
    defaults = {
      arn = "arn:aws:athena:us-east-1:111122223333:datacatalog/shop_glue"
    }
  }
}

variables {
  application     = "shop"
  environment     = "dev"
  name            = "analysts"
  kms_key_arn     = "arn:aws:kms:us-east-1:111122223333:key/1234abcd-12ab-34cd-86ef-1234567890ab"
  output_location = "s3://shop-dev-athena-results/"
}

run "defaults" {
  command = apply

  assert {
    condition     = aws_athena_workgroup.this.name == "shop-dev-analysts"
    error_message = "Workgroup name must be <application>-<environment>-<name>."
  }

  assert {
    condition     = aws_athena_workgroup.this.configuration[0].result_configuration[0].encryption_configuration[0].encryption_option == "SSE_KMS"
    error_message = "Query results must be encrypted with SSE_KMS."
  }

  assert {
    condition     = aws_athena_workgroup.this.configuration[0].result_configuration[0].encryption_configuration[0].kms_key_arn == "arn:aws:kms:us-east-1:111122223333:key/1234abcd-12ab-34cd-86ef-1234567890ab"
    error_message = "Query results must use kms_key_arn."
  }

  assert {
    condition     = aws_athena_workgroup.this.configuration[0].customer_content_encryption_configuration[0].kms_key == "arn:aws:kms:us-east-1:111122223333:key/1234abcd-12ab-34cd-86ef-1234567890ab"
    error_message = "Customer content must use kms_key_arn."
  }

  assert {
    condition     = aws_athena_workgroup.this.configuration[0].enforce_workgroup_configuration == true
    error_message = "The workgroup configuration must be enforced by default."
  }

  assert {
    condition = aws_athena_workgroup.this.tags == tomap({
      Application = "shop"
      Environment = "dev"
      Name        = "shop-dev-analysts"
      ManagedBy   = "Terraform"
    })
    error_message = "Workgroup tags must be the four mandatory tags."
  }
}

run "lambda_and_glue_catalogs" {
  command = apply

  variables {
    data_catalogs = {
      shop_glue = {
        type       = "GLUE"
        catalog_id = "444455556666"
      }
      crm = {
        type       = "LAMBDA"
        lambda_arn = "arn:aws:lambda:us-east-1:111122223333:function:athena-crm-connector"
      }
    }
  }

  assert {
    condition     = aws_athena_data_catalog.this["crm"].parameters["function"] == "arn:aws:lambda:us-east-1:111122223333:function:athena-crm-connector"
    error_message = "A LAMBDA catalog must pass its function ARN."
  }

  assert {
    condition     = aws_athena_data_catalog.this["shop_glue"].parameters["catalog-id"] == "444455556666"
    error_message = "A GLUE catalog must pass catalog_id."
  }
}

run "reject_alias_key" {
  command = plan

  variables {
    kms_key_arn = "alias/shop-dev"
  }

  expect_failures = [var.kms_key_arn]
}

run "reject_lambda_without_arn" {
  command = plan

  variables {
    data_catalogs = {
      crm = { type = "LAMBDA" }
    }
  }

  expect_failures = [var.data_catalogs]
}

run "reject_catalog_id_on_lambda" {
  command = plan

  variables {
    data_catalogs = {
      crm = {
        type       = "LAMBDA"
        lambda_arn = "arn:aws:lambda:us-east-1:111122223333:function:athena-crm-connector"
        catalog_id = "444455556666"
      }
    }
  }

  expect_failures = [var.data_catalogs]
}

run "reject_scan_cutoff_too_small" {
  command = plan

  variables {
    bytes_scanned_cutoff_per_query = 1024
  }

  expect_failures = [var.bytes_scanned_cutoff_per_query]
}
