# Plan-only composition test with mock providers: no AWS calls, no credentials. Account 111122223333.
# Subnet, security group and secret IDs and the target cluster ARN come from resources in the same
# plan, so they are unknown (R10): the proxy plans because its for_each keys are static labels and
# index keys and the target data source is chosen by the literal target.type.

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

  mock_data "aws_availability_zones" {
    defaults = {
      names    = ["us-east-1a", "us-east-1b", "us-east-1c", "us-east-1d"]
      zone_ids = ["use1-az1", "use1-az2", "use1-az4", "use1-az6"]
    }
  }

  mock_data "aws_rds_cluster" {
    defaults = {
      engine               = "aurora-postgresql"
      engine_mode          = "provisioned"
      db_subnet_group_name = "orders-dev-aurora"
    }
  }
}

mock_provider "aws" {
  alias = "replica"
}

run "proxy_plans_with_unknown_ids" {
  command = plan

  # Only the role ARN is made known at plan, to check that role_arn is wired to the role child.
  # Subnet, security group and secret IDs and the cluster ARN stay unknown.
  override_resource {
    target          = module.proxy.module.role.aws_iam_role.this
    override_during = plan
    values = {
      arn = "arn:aws:iam::111122223333:role/orders-dev-core-proxy"
    }
  }

  assert {
    condition     = output.proxy.name == "orders-dev-core"
    error_message = "The proxy plans with subnet, security group, secret IDs and the target ARN unknown at plan."
  }

  assert {
    condition     = output.proxy.role_arn == "arn:aws:iam::111122223333:role/orders-dev-core-proxy"
    error_message = "role_arn is the ARN of the role created through security/iam/role."
  }

  assert {
    condition     = output.proxy.alarm_arns == {} && output.proxy.endpoints == {}
    error_message = "No alarms and no additional endpoints by default."
  }
}
