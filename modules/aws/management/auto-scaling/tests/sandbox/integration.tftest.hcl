# Sandbox integration test. Applies real resources; run only in a sandbox account:
#
#   terraform test -test-directory=tests/sandbox -var 'sandbox_table_name=<provisioned-mode DynamoDB table>'
#
# The table must already exist in provisioned capacity mode in the provider's Region. The test
# registers it as a scalable target, so do not point it at a table another stack scales.
#
# Checks: the target, a target tracking policy and a scheduled action apply; Application Auto
# Scaling creates the policy alarms (spec OQ-6); the target carries the mandatory tags (OQ-9: the
# provider gives policies and scheduled actions no tags argument).

provider "aws" {}

variable "sandbox_table_name" {
  description = "Existing provisioned-mode DynamoDB table in the sandbox account."
  type        = string
}

variables {
  application = "sbx"
  environment = "dev"
  name        = "aas-it"
}

run "target_tracking_and_schedule" {
  variables {
    target = {
      service_namespace  = "dynamodb"
      resource_id        = "table/${var.sandbox_table_name}"
      scalable_dimension = "dynamodb:table:ReadCapacityUnits"
      min_capacity       = 1
      max_capacity       = 5
    }
    tags = {
      Purpose = "sandbox-integration"
    }
    policies = {
      read = {
        target_tracking_scaling_policy_configuration = {
          target_value = 70
          predefined_metric_specification = {
            predefined_metric_type = "DynamoDBReadCapacityUtilization"
          }
        }
      }
    }
    scheduled_actions = {
      sbx-floor = {
        schedule     = "cron(0 6 * * ? *)"
        timezone     = "Europe/Berlin"
        min_capacity = 1
        max_capacity = 5
      }
    }
  }

  assert {
    condition     = output.target_id != "" && output.arn != ""
    error_message = "The scalable target must be registered."
  }

  assert {
    condition     = length(output.policy_alarm_arns["read"]) >= 2
    error_message = "Application Auto Scaling must create the target tracking alarms (high and low) for the policy."
  }

  assert {
    condition     = lookup(aws_appautoscaling_target.this.tags_all, "ManagedBy", "") == "Terraform" && lookup(aws_appautoscaling_target.this.tags_all, "Purpose", "") == "sandbox-integration"
    error_message = "The target must carry the mandatory and caller tags."
  }

  assert {
    condition     = length(output.scheduled_action_arns) == 1
    error_message = "The scheduled action must be created."
  }
}
