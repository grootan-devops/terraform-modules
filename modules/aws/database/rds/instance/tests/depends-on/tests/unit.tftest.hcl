mock_provider "aws" {
  mock_data "aws_caller_identity" {
    defaults = { account_id = "111122223333" }
  }

  mock_data "aws_partition" {
    defaults = { partition = "aws", dns_suffix = "amazonaws.com" }
  }

  mock_data "aws_region" {
    defaults = { region = "us-east-1" }
  }

  mock_data "aws_kms_key" {
    defaults = { arn = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111", aws_account_id = "111122223333", enabled = true, key_state = "Enabled", key_manager = "CUSTOMER", key_spec = "SYMMETRIC_DEFAULT", key_usage = "ENCRYPT_DECRYPT" }
  }

  mock_ephemeral "aws_secretsmanager_secret_version" {
    defaults = { secret_string = "{\"password\":\"correct-horse-1\"}" }
  }

  mock_resource "aws_db_instance" {
    defaults = {
      address                  = "shop-prod-orders.c1a2b3c4d5e6.us-east-1.rds.amazonaws.com"
      arn                      = "arn:aws:rds:us-east-1:111122223333:db:shop-prod-orders"
      resource_id              = "db-ABCDEFGHIJKL01234"
      engine                   = "mysql"
      engine_version_actual    = "8.4.13"
      username                 = "dbadmin"
      kms_key_id               = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111"
      availability_zone        = "us-east-1a"
      engine_lifecycle_support = "open-source-rds-extended-support"
    }
  }

  mock_resource "aws_db_proxy" {
    defaults = {
      arn      = "arn:aws:rds:us-east-1:111122223333:db-proxy:prx-0123456789abcdef0"
      endpoint = "shop-prod-orders.proxy-c1a2b3c4d5e6.us-east-1.rds.amazonaws.com"
    }
  }

  mock_resource "aws_db_proxy_default_target_group" {
    defaults = { name = "default" }
  }

  mock_resource "aws_db_subnet_group" {
    defaults = { region = "us-east-1" }
  }

  mock_resource "aws_db_option_group" {
    defaults = { name = "shop-prod-orders-mysql-20261224" }
  }

  mock_resource "aws_iam_role" {
    defaults = { arn = "arn:aws:iam::111122223333:role/mocked" }
  }

  mock_resource "aws_cloudwatch_log_group" {
    defaults = { arn = "arn:aws:logs:us-east-1:111122223333:log-group:mocked" }
  }

  mock_resource "aws_cloudwatch_metric_alarm" {
    defaults = { arn = "arn:aws:cloudwatch:us-east-1:111122223333:alarm:mocked" }
  }

  mock_resource "aws_db_instance_automated_backups_replication" {
    defaults = { id = "arn:aws:rds:us-west-2:111122223333:auto-backup:ab-abc123" }
  }

  mock_resource "aws_rds_integration" {
    defaults = { arn = "arn:aws:rds:us-east-1:111122223333:integration:11111111-1111-4111-8111-111111111111" }
  }
}

run "first_plan" {
  command = plan

  variables {
    network_version = "a"
  }
}

run "make" {
  command = apply

  variables {
    network_version = "a"
  }

  assert {
    condition     = output.id == "shop-prod-orders"
    error_message = "The database must be made."
  }
}

run "nothing_changes" {
  command = plan

  variables {
    network_version = "a"
  }

  assert {
    condition     = output.resource_id == run.make.resource_id
    error_message = "The second plan must keep the database."
  }
}

run "network_changes" {
  command = plan

  variables {
    network_version = "b"
  }

  assert {
    condition     = output.id == "shop-prod-orders" && output.resource_id == run.make.resource_id
    error_message = "A change in depends_on must keep the database."
  }
}
