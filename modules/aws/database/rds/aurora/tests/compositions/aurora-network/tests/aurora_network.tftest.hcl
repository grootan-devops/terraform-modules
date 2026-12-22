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
      names    = ["us-east-1a", "us-east-1b", "us-east-1c"]
      zone_ids = ["use1-az1", "use1-az2", "use1-az3"]
    }
  }

  mock_data "aws_rds_engine_version" {
    defaults = {
      version                   = "16.4"
      version_actual            = "16.4"
      parameter_group_family    = "aurora-postgresql16"
      exportable_log_types      = ["instance", "postgresql", "iam-db-auth-error"]
      supports_global_databases = true
    }
  }
}

mock_provider "aws" {
  alias = "replica"
}

# Plan only: the key, VPC, subnets and security group do not exist yet, so subnet and security
# group IDs are unknown and the late network checks wait for apply. The plan must still succeed.
run "aurora_on_new_network" {
  command = plan

  assert {
    condition     = output.aurora.id == "orders-dev-ledger" && output.aurora.name == "orders-dev-ledger"
    error_message = "The cluster identifier is known at plan."
  }

  assert {
    condition     = output.aurora.instance_ids == { i1 = "orders-dev-ledger-i1", i2 = "orders-dev-ledger-i2" }
    error_message = "Instance keys and identifiers are known at plan even with unknown subnet IDs."
  }

  assert {
    condition     = output.aurora.reader_autoscaling_target == null
    error_message = "Serverless v2 has no reader Auto Scaling target."
  }

  assert {
    condition     = length(module.aurora.log_group_arns) == 2 && output.log_group_arns_in_key_policy == ["arn:aws:logs:us-east-1:111122223333:log-group:/aws/rds/cluster/orders-dev-ledger/postgresql", "arn:aws:logs:us-east-1:111122223333:log-group:/aws/rds/cluster/orders-dev-ledger/iam-db-auth-error"]
    error_message = "The key policy names /aws/rds/cluster/<cluster_identifier>/<type> for each exported type."
  }
}
