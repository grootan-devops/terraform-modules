mock_provider "aws" {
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

  mock_data "aws_availability_zones" {
    defaults = {
      names = ["us-east-1a", "us-east-1b", "us-east-1c"]
    }
  }
}

# The key, VPC, subnet and client security group IDs are unknown at plan. The plan must still succeed:
# every for_each key in the cache module is known, and the checks that need the IDs run at apply.
run "plan_with_unknown_ids" {
  command = plan

  assert {
    condition     = module.valkey.name == "orders-dev-cache"
    error_message = "The cache name must be known at plan."
  }

  assert {
    condition     = length(module.valkey.alarm_arns) == 18
    error_message = "Alarm keys come from the topology and must be known at plan (9 kinds times 2 nodes)."
  }

  assert {
    condition     = keys(module.valkey.log_group_names) == ["engine_log", "slow_log"]
    error_message = "Log group keys must be known at plan."
  }

  assert {
    condition     = keys(module.valkey.user_ids) == ["app"]
    error_message = "User keys must be known at plan."
  }
}
