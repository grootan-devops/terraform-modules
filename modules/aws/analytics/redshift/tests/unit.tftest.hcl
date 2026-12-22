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

  mock_resource "aws_redshiftserverless_namespace" {
    defaults = {
      arn                       = "arn:aws:redshift-serverless:us-east-1:111122223333:namespace/abc"
      admin_password_secret_arn = "arn:aws:secretsmanager:us-east-1:111122223333:secret:redshift!shop-dev-warehouse-AbCdEf"
    }
  }

  mock_resource "aws_redshiftserverless_workgroup" {
    defaults = {
      arn = "arn:aws:redshift-serverless:us-east-1:111122223333:workgroup/def"
    }
  }
}

variables {
  application = "shop"
  environment = "dev"
  name        = "warehouse"
  kms_key_arn = "arn:aws:kms:us-east-1:111122223333:key/1234abcd-12ab-34cd-86ef-1234567890ab"
  workgroup = {
    subnet_ids = ["subnet-0aaa1111", "subnet-0bbb2222", "subnet-0ccc3333"]
  }
}

run "defaults" {
  command = apply

  assert {
    condition     = aws_redshiftserverless_namespace.this.namespace_name == "shop-dev-warehouse"
    error_message = "Namespace name must be <application>-<environment>-<name>."
  }

  assert {
    condition     = aws_redshiftserverless_namespace.this.kms_key_id == "arn:aws:kms:us-east-1:111122223333:key/1234abcd-12ab-34cd-86ef-1234567890ab"
    error_message = "Namespace must be encrypted with kms_key_arn."
  }

  assert {
    condition     = aws_redshiftserverless_namespace.this.manage_admin_password == true
    error_message = "The admin password must be managed by Redshift, never set by the module."
  }

  assert {
    condition     = aws_redshiftserverless_namespace.this.admin_password_secret_kms_key_id == "arn:aws:kms:us-east-1:111122223333:key/1234abcd-12ab-34cd-86ef-1234567890ab"
    error_message = "The managed admin secret must be encrypted with kms_key_arn."
  }

  assert {
    condition     = aws_redshiftserverless_namespace.this.log_exports == tolist(["userlog", "connectionlog", "useractivitylog"])
    error_message = "All three log types must export by default."
  }

  assert {
    condition     = aws_redshiftserverless_workgroup.this.publicly_accessible == false && aws_redshiftserverless_workgroup.this.base_capacity == 128
    error_message = "The workgroup must be private with a 128 RPU base by default."
  }

  assert {
    condition     = aws_redshiftserverless_workgroup.this.workgroup_name == "shop-dev-warehouse"
    error_message = "Workgroup name must be <application>-<environment>-<name>."
  }
}

run "reject_alias_key" {
  command = plan

  variables {
    kms_key_arn = "alias/shop-dev"
  }

  expect_failures = [var.kms_key_arn]
}

run "reject_default_role_not_in_list" {
  command = plan

  variables {
    iam_role_arns        = ["arn:aws:iam::111122223333:role/shop-dev-copy"]
    default_iam_role_arn = "arn:aws:iam::111122223333:role/other"
  }

  expect_failures = [aws_redshiftserverless_namespace.this]
}

run "reject_two_subnets" {
  command = plan

  variables {
    workgroup = {
      subnet_ids = ["subnet-0aaa1111", "subnet-0bbb2222"]
    }
  }

  expect_failures = [var.workgroup]
}

run "reject_max_below_base" {
  command = plan

  variables {
    workgroup = {
      base_capacity = 128
      max_capacity  = 64
      subnet_ids    = ["subnet-0aaa1111", "subnet-0bbb2222", "subnet-0ccc3333"]
    }
  }

  expect_failures = [var.workgroup]
}

run "reject_rdsdb_admin" {
  command = plan

  variables {
    admin_username = "rdsdb"
  }

  expect_failures = [var.admin_username]
}
