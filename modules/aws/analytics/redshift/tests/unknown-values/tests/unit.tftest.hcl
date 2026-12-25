mock_provider "aws" {
  mock_data "aws_caller_identity" {
    defaults = { account_id = "111122223333" }
  }

  mock_data "aws_partition" {
    defaults = { partition = "aws" }
  }

  mock_data "aws_region" {
    defaults = { region = "us-east-1" }
  }

  mock_data "aws_kms_key" {
    defaults = { arn = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111", aws_account_id = "111122223333", enabled = true, key_manager = "CUSTOMER", key_spec = "SYMMETRIC_DEFAULT", key_state = "Enabled", key_usage = "ENCRYPT_DECRYPT" }
  }

  mock_ephemeral "aws_secretsmanager_secret_version" {
    defaults = { secret_string = "{\"password\":\"Only-for-tests1\"}" }
  }

  mock_resource "aws_redshiftserverless_namespace" {
    defaults = { arn = "arn:aws:redshift-serverless:us-east-1:111122223333:namespace/22222222-2222-4222-8222-222222222222", namespace_id = "22222222-2222-4222-8222-222222222222" }
  }

  mock_resource "aws_redshiftserverless_workgroup" {
    defaults = { arn = "arn:aws:redshift-serverless:us-east-1:111122223333:workgroup/33333333-3333-4333-8333-333333333333", endpoint = [{ address = "shop-prod-reports.111122223333.us-east-1.redshift-serverless.amazonaws.com", port = 5439, vpc_endpoint = [] }] }
  }

  mock_resource "aws_redshiftserverless_usage_limit" {
    defaults = { id = "limit-1", arn = "arn:aws:redshift-serverless:us-east-1:111122223333:usagelimit/limit-1" }
  }

  mock_resource "aws_redshiftserverless_endpoint_access" {
    defaults = { address = "offices.example" }
  }

  mock_resource "aws_redshift_cluster" {
    defaults = { arn = "arn:aws:redshift:us-east-1:111122223333:cluster:shop-prod-reports", cluster_namespace_arn = "arn:aws:redshift:us-east-1:111122223333:namespace:22222222-2222-4222-8222-222222222222", dns_name = "shop-prod-reports.abc.us-east-1.redshift.amazonaws.com" }
  }

  mock_resource "aws_redshift_usage_limit" {
    defaults = { id = "limit-1" }
  }

  mock_resource "aws_redshift_endpoint_access" {
    defaults = { address = "offices.example" }
  }

  mock_resource "aws_iam_role" {
    defaults = { arn = "arn:aws:iam::111122223333:role/mocked" }
  }

  mock_resource "aws_cloudwatch_metric_alarm" {
    defaults = { arn = "arn:aws:cloudwatch:us-east-1:111122223333:alarm:mocked" }
  }

  mock_resource "aws_cloudwatch_log_group" {
    defaults = { arn = "arn:aws:logs:us-east-1:111122223333:log-group:mocked" }
  }



}

run "plan" {
  command = plan

  override_data {
    target = module.warehouse.data.aws_subnet.this[0]
    values = { availability_zone = "us-east-1a" }
  }

  override_data {
    target = module.warehouse.data.aws_subnet.this[1]
    values = { availability_zone = "us-east-1b" }
  }

  assert {
    condition     = length(module.warehouse.alarm_arns) == 0
    error_message = "ARNs from the same run must not stop the plan."
  }
}

run "apply" {
  command = apply

  override_data {
    target = module.warehouse.data.aws_subnet.this[0]
    values = { availability_zone = "us-east-1a" }
  }

  override_data {
    target = module.warehouse.data.aws_subnet.this[1]
    values = { availability_zone = "us-east-1b" }
  }

  assert {
    condition     = module.warehouse.data_role_arn == "arn:aws:iam::111122223333:role/mocked"
    error_message = "The role must get the ARNs."
  }
}
