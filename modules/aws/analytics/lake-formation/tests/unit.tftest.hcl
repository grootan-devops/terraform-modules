mock_provider "aws" {
  mock_resource "aws_lakeformation_data_lake_settings" {
    defaults = {
      catalog_id = "111122223333"
    }
  }

  mock_resource "aws_lakeformation_resource" {
    defaults = {
      arn = "arn:aws:s3:::shop-dev-lake"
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
  application      = "shop"
  environment      = "dev"
  name             = "lake"
  kms_key_arn      = "arn:aws:kms:us-east-1:111122223333:key/1234abcd-12ab-34cd-86ef-1234567890ab"
  data_lake_admins = ["arn:aws:iam::111122223333:role/lake-admin"]
  locations = {
    sales = {
      s3_arn   = "arn:aws:s3:::shop-dev-lake/sales"
      role_arn = "arn:aws:iam::111122223333:role/lake-registration"
    }
  }
  database_grants = {
    analysts = {
      principal_arn = "arn:aws:iam::111122223333:role/analyst"
      database_name = "sales"
      permissions   = ["DESCRIBE"]
    }
  }
  table_grants = {
    analysts_all_tables = {
      principal_arn = "arn:aws:iam::111122223333:role/analyst"
      database_name = "sales"
      permissions   = ["SELECT"]
    }
  }
  location_grants = {
    analysts = {
      principal_arn = "arn:aws:iam::111122223333:role/analyst"
      location_arn  = "arn:aws:s3:::shop-dev-lake/sales"
    }
  }
}

run "defaults" {
  command = plan

  assert {
    condition     = aws_lakeformation_data_lake_settings.this.admins == tolist(["arn:aws:iam::111122223333:role/lake-admin"])
    error_message = "The data lake admins must be the data_lake_admins input."
  }

  assert {
    condition     = output.name == "shop-dev-lake"
    error_message = "The rendered label must be <application>-<environment>-<name>."
  }

  assert {
    condition     = output.arn == "arn:aws:glue:us-east-1:111122223333:catalog"
    error_message = "The catalog ARN must be the Glue catalog of the account and Region."
  }

  assert {
    condition     = aws_glue_data_catalog_encryption_settings.this.data_catalog_encryption_settings[0].encryption_at_rest[0].catalog_encryption_mode == "SSE-KMS"
    error_message = "The Data Catalog must be encrypted with SSE-KMS."
  }

  assert {
    condition     = length(aws_lakeformation_permissions.table) == 1
    error_message = "One table grant must produce one permissions resource."
  }
}

run "wildcard_table_grant" {
  command = plan

  variables {
    table_grants = {
      all_sales = {
        principal_arn = "arn:aws:iam::111122223333:role/analyst"
        database_name = "sales"
        permissions   = ["SELECT"]
      }
    }
  }

  assert {
    condition     = aws_lakeformation_permissions.table["all_sales"].table[0].wildcard == true
    error_message = "A table grant without table_name must be a wildcard grant."
  }
}

run "rejects_alias_kms_key" {
  command = plan

  variables {
    kms_key_arn = "alias/lake"
  }

  expect_failures = [var.kms_key_arn]
}

run "rejects_role_and_service_linked_role" {
  command = plan

  variables {
    locations = {
      sales = {
        s3_arn                  = "arn:aws:s3:::shop-dev-lake/sales"
        role_arn                = "arn:aws:iam::111122223333:role/lake-registration"
        use_service_linked_role = true
      }
    }
  }

  expect_failures = [var.locations]
}

run "rejects_grant_option_not_in_permissions" {
  command = plan

  variables {
    database_grants = {
      analysts = {
        principal_arn                 = "arn:aws:iam::111122223333:role/analyst"
        database_name                 = "sales"
        permissions                   = ["DESCRIBE"]
        permissions_with_grant_option = ["DROP"]
      }
    }
  }

  expect_failures = [var.database_grants]
}

run "rejects_location_grant_on_unregistered_location" {
  command = plan

  variables {
    location_grants = {
      other = {
        principal_arn = "arn:aws:iam::111122223333:role/analyst"
        location_arn  = "arn:aws:s3:::shop-dev-lake/marketing"
      }
    }
  }

  expect_failures = [var.location_grants]
}
