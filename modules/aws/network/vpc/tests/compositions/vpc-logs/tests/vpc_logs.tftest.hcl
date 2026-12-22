mock_provider "aws" {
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
    }
  }

  mock_resource "aws_iam_role" {
    defaults = {
      arn = "arn:aws:iam::111122223333:role/orders-dev-core-flow-logs"
    }
  }

  mock_resource "aws_cloudwatch_log_group" {
    defaults = {
      arn = "arn:aws:logs:us-east-1:111122223333:log-group:/aws/vpc/orders-dev-core/flow-logs"
    }
  }
}

mock_provider "aws" {
  alias = "replica"
}

run "key_feeds_vpc_flow_logs" {
  command = apply

  assert {
    condition     = output.vpc.kms_key_arn == output.kms_key_arn
    error_message = "The VPC module reads back the key created by security/kms."
  }

  assert {
    condition     = output.flow_log_group_arn_in_key_policy == "arn:aws:logs:us-east-1:111122223333:log-group:/aws/vpc/${output.vpc.name}/flow-logs"
    error_message = "The key policy encryption context names /aws/vpc/<rendered_name>/flow-logs, the group the VPC module creates."
  }

  assert {
    condition     = output.vpc.flow_log_group_arn == output.flow_log_group_arn_in_key_policy
    error_message = "The flow log group ARN matches the ARN in the key policy (no :* suffix)."
  }

  assert {
    condition     = output.vpc.role_arn != null
    error_message = "The flow log role is created."
  }

  assert {
    condition     = length(output.vpc.private_subnet_ids) == length(output.vpc.availability_zone_names) && length(output.vpc.availability_zone_names) == 3
    error_message = "subnet_ids[\"private\"] has one subnet per AZ."
  }
}
