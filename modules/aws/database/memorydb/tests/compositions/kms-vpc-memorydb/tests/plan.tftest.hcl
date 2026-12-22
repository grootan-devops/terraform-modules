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

# The topic ARN is made known at plan so the module's alarm_actions check can be evaluated (an unknown
# ARN leaves the check "known after apply", which terraform test reports as an error).
override_resource {
  target          = module.alerts.aws_sns_topic.this
  override_during = plan
  values = {
    arn = "arn:aws:sns:us-east-1:111122223333:orders-dev-alerts"
  }
}

# The key, VPC, subnet and client security group IDs are unknown at plan. The plan must still succeed:
# every for_each key in the MemoryDB module is known, and the checks that need the IDs (key check,
# subnet VPC and Availability Zone checks) run at apply.
run "plan_with_unknown_ids" {
  command = plan

  assert {
    condition     = module.memorydb.name == "orders-dev-store"
    error_message = "The cluster name must be known at plan."
  }

  assert {
    condition     = length(module.memorydb.alarm_arns) == 20
    error_message = "Alarm keys come from the topology and must be known at plan (10 kinds times 2 nodes)."
  }

  assert {
    condition     = keys(module.memorydb.user_arns) == ["app"]
    error_message = "User keys must be known at plan."
  }

  assert {
    condition     = module.memorydb.acl_name == "orders-dev-store-acl"
    error_message = "The module ACL name must be known at plan."
  }
}
