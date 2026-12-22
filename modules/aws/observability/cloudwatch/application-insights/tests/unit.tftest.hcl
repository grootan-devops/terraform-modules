mock_provider "aws" {}

variables {
  application         = "orders"
  environment         = "dev"
  name                = "api"
  resource_group_name = "orders-dev-api"
}

run "defaults_do_not_auto_configure" {
  command = plan

  assert {
    condition     = aws_applicationinsights_application.this.auto_config_enabled == false && aws_applicationinsights_application.this.auto_create == false
    error_message = "Automatic configuration must be off by default."
  }

  assert {
    condition     = aws_applicationinsights_application.this.tags["Name"] == "orders-dev-api" && aws_applicationinsights_application.this.tags["ManagedBy"] == "Terraform"
    error_message = "Name and ManagedBy governance tags must be applied."
  }
}

run "ops_center_with_topic" {
  command = plan

  variables {
    ops_center_enabled     = true
    ops_item_sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:ops-items"
  }

  assert {
    condition     = aws_applicationinsights_application.this.ops_center_enabled == true
    error_message = "OpsCenter must be enabled when requested."
  }
}

run "rejects_topic_without_ops_center" {
  command = plan

  variables {
    ops_item_sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:ops-items"
  }

  expect_failures = [var.ops_item_sns_topic_arn]
}

run "rejects_bad_topic_arn" {
  command = plan

  variables {
    ops_center_enabled     = true
    ops_item_sns_topic_arn = "not-an-arn"
  }

  expect_failures = [var.ops_item_sns_topic_arn]
}

run "rejects_bad_grouping_type" {
  command = plan

  variables {
    grouping_type = "ACCOUNT"
  }

  expect_failures = [var.grouping_type]
}

run "rejects_bad_resource_group_name" {
  command = plan

  variables {
    resource_group_name = "orders dev"
  }

  expect_failures = [var.resource_group_name]
}

run "rejects_bad_environment" {
  command = plan

  variables {
    environment = "production"
  }

  expect_failures = [var.environment]
}
