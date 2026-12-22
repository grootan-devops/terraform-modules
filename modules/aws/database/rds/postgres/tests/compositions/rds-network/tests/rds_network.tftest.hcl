# Plan-only composition test. Mock provider only: no AWS calls, account 111122223333.
# override_during = plan makes mocked computed values (key ARN, VPC and subnet IDs, topic ARN, the
# managed master secret) known at plan, so nothing is applied, even in memory. Needs Terraform 1.11
# or later. network/vpc runs for real; only its private subnet IDs are pinned, because mock IDs are
# random strings that fail the RDS module's subnet ID pattern. The RDS module's inline key check
# (data.aws_kms_key) reads a key created in the same plan, so Terraform defers that read, its
# postconditions and everything that takes the checked key ARN (kms_key_id, kms_key_arn output) to
# apply; this test does not assert them. The unit test asserts the key wiring.
mock_provider "aws" {
  override_during = plan

  mock_data "aws_caller_identity" {
    defaults = {
      account_id = "111122223333"
      arn        = "arn:aws:iam::111122223333:role/terraform"
      user_id    = "AROAEXAMPLEID:terraform"
    }
  }

  mock_data "aws_partition" {
    defaults = {
      partition          = "aws"
      dns_suffix         = "amazonaws.com"
      reverse_dns_prefix = "com.amazonaws"
    }
  }

  mock_data "aws_region" {
    defaults = {
      region      = "us-east-1"
      name        = "us-east-1"
      description = "US East (N. Virginia)"
      endpoint    = "ec2.us-east-1.amazonaws.com"
    }
  }

  mock_data "aws_kms_key" {
    defaults = {
      arn            = "arn:aws:kms:us-east-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"
      key_state      = "Enabled"
      enabled        = true
      key_manager    = "CUSTOMER"
      key_spec       = "SYMMETRIC_DEFAULT"
      key_usage      = "ENCRYPT_DECRYPT"
      aws_account_id = "111122223333"
    }
  }

  mock_data "aws_availability_zones" {
    defaults = {
      names    = ["us-east-1a", "us-east-1b", "us-east-1c", "us-east-1d"]
      zone_ids = ["use1-az1", "use1-az2", "use1-az3", "use1-az4"]
    }
  }

  mock_data "aws_rds_engine_version" {
    defaults = {
      parameter_group_family = "postgres17"
      status                 = "available"
      exportable_log_types   = ["postgresql", "upgrade", "iam-db-auth-error"]
      version_actual         = "17.4"
    }
  }

  mock_data "aws_subnet" {
    defaults = {
      vpc_id            = "vpc-0123456789abcdef0"
      availability_zone = "us-east-1a"
    }
  }

  mock_data "aws_security_group" {
    defaults = {
      vpc_id = "vpc-0123456789abcdef0"
      name   = "orders-dev-ledger-db"
    }
  }

  mock_resource "aws_kms_key" {
    defaults = {
      arn    = "arn:aws:kms:us-east-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"
      key_id = "0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"
    }
  }

  mock_resource "aws_vpc" {
    defaults = {
      id                        = "vpc-0123456789abcdef0"
      arn                       = "arn:aws:ec2:us-east-1:111122223333:vpc/vpc-0123456789abcdef0"
      default_security_group_id = "sg-0123456789abcdef0"
      default_network_acl_id    = "acl-0123456789abcdef0"
      default_route_table_id    = "rtb-0123456789abcdef0"
      main_route_table_id       = "rtb-0123456789abcdef0"
    }
  }

  mock_resource "aws_nat_gateway" {
    defaults = {
      id                           = "nat-0123456789abcdef0"
      public_ip                    = "203.0.113.10"
      regional_nat_gateway_address = []
    }
  }

  mock_resource "aws_security_group" {
    defaults = {
      id = "sg-0ddddddddddddddd1"
    }
  }

  mock_resource "aws_sns_topic" {
    defaults = {
      arn = "arn:aws:sns:us-east-1:111122223333:orders-dev-ops-alerts"
      id  = "arn:aws:sns:us-east-1:111122223333:orders-dev-ops-alerts"
    }
  }

  mock_resource "aws_iam_role" {
    defaults = {
      arn = "arn:aws:iam::111122223333:role/orders-dev-mock"
    }
  }

  mock_resource "aws_cloudwatch_log_group" {
    defaults = {
      arn = "arn:aws:logs:us-east-1:111122223333:log-group:/aws/mock"
    }
  }

  mock_resource "aws_cloudwatch_metric_alarm" {
    defaults = {
      arn = "arn:aws:cloudwatch:us-east-1:111122223333:alarm:orders-dev-ledger-mock"
    }
  }

  mock_resource "aws_db_instance" {
    defaults = {
      arn         = "arn:aws:rds:us-east-1:111122223333:db:orders-dev-ledger"
      resource_id = "db-ABCDEFGHIJKLMNOPQRSTUVWXY2"
      endpoint    = "orders-dev-ledger.c0ffee123456.us-east-1.rds.amazonaws.com:5432"
      address     = "orders-dev-ledger.c0ffee123456.us-east-1.rds.amazonaws.com"
      master_user_secret = [
        {
          secret_arn    = "arn:aws:secretsmanager:us-east-1:111122223333:secret:rds!db-0d4b3c7e-AbCdEf"
          kms_key_id    = "arn:aws:kms:us-east-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"
          secret_status = "active"
        },
      ]
    }
  }
}

mock_provider "aws" {
  alias           = "replica"
  override_during = plan
}

override_resource {
  target          = module.vpc.aws_subnet.this["private-0"]
  override_during = plan
  values = {
    id = "subnet-0bbbbbbbbbbbbbb01"
  }
}

override_resource {
  target          = module.vpc.aws_subnet.this["private-1"]
  override_during = plan
  values = {
    id = "subnet-0bbbbbbbbbbbbbb02"
  }
}

override_resource {
  target          = module.vpc.aws_subnet.this["private-2"]
  override_during = plan
  values = {
    id = "subnet-0bbbbbbbbbbbbbb03"
  }
}

# The RDS module reads the subnets back; the second and third are in other AZs.
override_data {
  target = module.rds.data.aws_subnet.this["1"]
  values = {
    vpc_id            = "vpc-0123456789abcdef0"
    availability_zone = "us-east-1b"
  }
}

override_data {
  target = module.rds.data.aws_subnet.this["2"]
  values = {
    vpc_id            = "vpc-0123456789abcdef0"
    availability_zone = "us-east-1c"
  }
}

run "rds_on_vpc_with_key_and_topic" {
  command = plan

  assert {
    condition     = output.private_subnet_ids == ["subnet-0bbbbbbbbbbbbbb01", "subnet-0bbbbbbbbbbbbbb02", "subnet-0bbbbbbbbbbbbbb03"] && output.rds.db_subnet_group_name == "orders-dev-ledger-sng"
    error_message = "The private subnets of network/vpc feed the RDS subnet group."
  }

  assert {
    condition     = output.rds_log_group_arns_in_key_policy == { for type in ["postgresql", "upgrade"] : type => "arn:aws:logs:us-east-1:111122223333:log-group:/aws/rds/instance/${output.rds.name}/${type}" }
    error_message = "The key policy encryption contexts name /aws/rds/instance/<identifier>/<type>, the groups the RDS module creates."
  }

  assert {
    condition     = toset(keys(output.rds.log_group_arns)) == toset(["postgresql", "upgrade"])
    error_message = "One RDS log group per export."
  }

  assert {
    condition     = output.rds.master_user_secret_arn == "arn:aws:secretsmanager:us-east-1:111122223333:secret:rds!db-0d4b3c7e-AbCdEf" && output.rds.endpoint == "orders-dev-ledger.c0ffee123456.us-east-1.rds.amazonaws.com:5432"
    error_message = "endpoint and master_user_secret_arn reach the stack."
  }

  assert {
    condition     = output.rds.role_arn != null
    error_message = "The Enhanced Monitoring role is created through security/iam/role."
  }

  assert {
    condition     = toset(keys(output.rds.alarm_arns)) == toset(["cpu_utilization", "free_storage_space", "freeable_memory", "read_latency", "write_latency", "maximum_used_transaction_ids"])
    error_message = "The real alarm module accepts the six default RDS alarms and notifies the sns module's topic."
  }

  assert {
    condition     = output.sns_topic_arn == "arn:aws:sns:us-east-1:111122223333:orders-dev-ops-alerts"
    error_message = "The topic from integration/sns is the alarm action."
  }
}
