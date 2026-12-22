# Composition plan test: security/kms and security/iam/role feed analytics/kinesis, and a Lambda
# event source mapping consumes its outputs. Mock provider only: no credentials, no AWS calls.
# Resource attributes stay unknown at plan, so the key ARN and the role ARN reach the module
# unknown; the plan must still succeed (validations and the key check defer to apply).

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
}

run "plan_with_unknown_key_and_role" {
  command = plan

  assert {
    condition     = module.kinesis.name == "orders-dev-events"
    error_message = "The stream name must be known at plan."
  }

  assert {
    condition     = aws_lambda_event_source_mapping.shared.starting_position == "LATEST" && aws_lambda_event_source_mapping.fan_out.function_name == "orders-dev-reader"
    error_message = "Both event source mappings must be planned from the module's arn and consumer_arns outputs."
  }

  assert {
    condition     = length(module.kinesis.alarm_arns) == 0
    error_message = "Alarms stay off by default in the composition."
  }
}
